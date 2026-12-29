package hollybike.api.services.season

import hollybike.api.services.rider.*
import hollybike.api.types.event.EEventStatus
import kotlinx.serialization.json.*
import java.security.MessageDigest
import java.sql.Connection
import java.util.HexFormat
import kotlin.math.abs
import kotlin.math.roundToInt

private fun Connection.motorcycles(owner: Int) = prepareStatement("""
    SELECT id,brand,model,consumption_dl,tank_dl FROM rider_bikes WHERE owner=? ORDER BY archived,active DESC,id
""").use {
    it.setInt(1, owner)
    it.executeQuery().use { r -> buildList {
        while (r.next()) {
            val name = r.getString(2) + " " + r.getString(3)
            add(SeasonBike("m:" + r.getInt(1), name, "moto", false,
                (r.getObject(4) as Int?)?.div(10.0), (r.getObject(5) as Int?)?.div(10.0)))
        }
    } }
}

private fun Connection.outings(owner: Int) = prepareStatement("""
    SELECT e.id_event,e.name,e.start_date_time,COALESCE((s.options::jsonb -> c.choice ->> 'activity'),e.activity)
    FROM event_participations p JOIN users u ON u.id_user=p."user"
    JOIN events e ON p.event=e.id_event AND e.association=u.association
    LEFT JOIN season_sessions s ON s.event=e.id_event
    LEFT JOIN season_choices c ON c.event=e.id_event AND c.member=p."user"
    WHERE p."user"=? AND p.is_joined AND e.status IN (?,?,?)
      AND COALESCE(e.end_date_time, e.start_date_time+interval '4 hours')>=CURRENT_TIMESTAMP
    ORDER BY e.start_date_time
""").use {
    it.setInt(1, owner)
    it.setInt(2, EEventStatus.Scheduled.value)
    it.setInt(3, EEventStatus.Pending.value)
    it.setInt(4, EEventStatus.Now.value)
    it.executeQuery().use { r -> buildList {
        while (r.next()) if (r.getString(4).cycle()) {
            add(Outing(r.getInt(1), r.getString(2), r.getTimestamp(3).time, r.getString(4)))
        }
    } }
}

// Read only metadata here. A private track is fetched only for its owner on the record endpoint.
internal fun Connection.phoneLogs(owner: Int): List<SportRecord> = prepareStatement("""
    WITH private AS MATERIALIZED (
        SELECT ride_id,journal::jsonb AS j FROM rider_personal_rides WHERE owner=? AND journal IS NOT NULL
    )
    SELECT 'p:'||ride_id,j->>'name',(j->'fixes'->0->>0)::bigint,COALESCE(j->>'activity','moto'),
        (j->>'seconds')::bigint,(j->>'meters')::float8,(j->>'bike')::int,j->>'cycle'
    FROM private
    UNION ALL
    SELECT 'j:'||id_user_journey,name,(extract(epoch from created_at)*1000)::bigint,activity,
        total_time,total_distance,rider_bike,rider_cycle FROM users_journeys WHERE "user"=?
""").use {
    it.setInt(1, owner)
    it.setInt(2, owner)
    it.executeQuery().use { r -> buildList {
        while (r.next()) {
            val cycle = r.getString(8)?.let { obj -> Json.decodeFromString<JsonObject>(obj) }
            val mode = r.getString(4)
            val name = (cycle?.get("name") as? JsonPrimitive)?.contentOrNull
            val bike = if (mode == "moto") r.getInt(7).takeIf { id -> id > 0 }?.let { id -> "m:$id" }
                else name?.takeIf { n -> n.label(60) }?.let { n -> "c:$mode:$n" }
            add(SportRecord(r.getString(1), r.getString(2) ?: "Trajet du club", mode, r.getLong(3),
                (r.getObject(5) as? Number)?.toInt(), (r.getObject(6) as? Number)?.toDouble()?.roundToInt(),
                bike = bike, electric = (cycle?.get("electric") as? JsonPrimitive)?.booleanOrNull == true,
                load = (cycle?.get("load") as? JsonPrimitive)?.doubleOrNull?.takeIf { n -> n in 0.0..150.0 } ?: 0.0))
        }
    } }
}

internal fun Connection.season(owner: Int): Pair<Int, SeasonPlan> =
    prepareStatement("SELECT revision,plan FROM rider_seasons WHERE owner=?").use {
        it.setInt(1, owner)
        it.executeQuery().use { r -> if (r.next()) r.getInt(1) to Json.decodeFromString<SeasonPlan>(r.getString(2))
            else 0 to SeasonPlan() }
    }

private fun Connection.save(owner: Int, plan: SeasonPlan) {
    val body = Json.encodeToString(plan)
    require(body.length <= 8_000_000)
    prepareStatement("""
        INSERT INTO rider_seasons(owner,plan) VALUES(?,?) ON CONFLICT(owner)
        DO UPDATE SET revision=rider_seasons.revision+1,plan=excluded.plan
    """).use {
        it.setInt(1, owner)
        it.setString(2, body)
        it.executeUpdate()
    }
}

private fun Connection.saveSamples(owner: Int, key: String, samples: List<SeasonSample>) {
    prepareStatement("INSERT INTO rider_sport_tracks(owner,record_key,samples) VALUES(?,?,?)").use {
        it.setInt(1, owner)
        it.setString(2, key)
        it.setString(3, Json.encodeToString(samples))
        it.executeUpdate()
    }
}

internal fun Connection.sportSamples(owner: Int, key: String): List<SeasonSample> =
    prepareStatement("SELECT samples FROM rider_sport_tracks WHERE owner=? AND record_key=?").use {
        it.setInt(1, owner)
        it.setString(2, key)
        it.executeQuery().use { r ->
            if (!r.next()) throw PersonalRideMissing()
            Json.decodeFromString<List<SeasonSample>>(r.getString(1))
        }
    }

private fun Connection.finish(owner: Int, plan: SeasonPlan, c: SeasonChange): SeasonPlan {
    val item = plan.sessions.find { it.id == c.id } ?: throw PersonalRideMissing()
    val result = requireNotNull(c.result)
    result.validate(item)
    val summary = result.copy(samples = emptyList())
    val key = "t:${item.id}"
    if (item.result != null) {
        if (item.result != summary || sportSamples(owner, key) != result.samples) throw PersonalRideConflict()
        return plan
    }
    saveSamples(owner, key, result.samples)
    return plan.copy(sessions = plan.sessions.map { if (it.id == item.id) item.copy(result = summary) else it })
}

private fun Connection.adjust(owner: Int, plan: SeasonPlan, bike: SeasonBike, records: List<SportRecord>): SeasonPlan {
    val rate = requireNotNull(bike.observed(plan.readings, records).rate)
    if (bike.activity != "moto") return plan.setCycle(bike.copy(estimate = rate))
    val updated = (rate * 10).roundToInt()
    require(updated in 5..400)
    prepareStatement("UPDATE rider_bikes SET consumption_dl=? WHERE owner=? AND id=?").use {
        it.setInt(1, updated)
        it.setInt(2, owner)
        it.setInt(3, bike.key.removePrefix("m:").toInt())
        if (it.executeUpdate() != 1) throw PersonalRideMissing()
    }
    return plan.copy()
}

private fun SeasonPlan.editSession(c: SeasonChange): SeasonPlan {
    val item = sessions.find { it.id == c.id } ?: throw PersonalRideMissing()
    if (c.action == "removeSession") {
        if (item.result != null) throw PersonalRideConflict()
        return copy(sessions = sessions - item)
    }
    val feeling = requireNotNull(c.feeling)
    require(item.result != null && feeling.length <= 600 && '\u0000' !in feeling)
    return copy(sessions = sessions.map { if (it.id == item.id) item.copy(feeling = feeling.trim()) else it })
}

private fun Connection.view(
    owner: Int, revision: Int, plan: SeasonPlan, phone: List<SportRecord>, outings: List<Outing>,
): SeasonView {
    val records = plan.records(phone)
    val bikes = plan.equipment(motorcycles(owner), records)
    val expenses = bikes.filter { it.electric || it.activity == "moto" }.map { it.observed(plan.readings, records) }
    return SeasonView(revision, owner, plan.goal, plan.sessions, outings, records, bikes,
        plan.components.map { it.count(records) }, plan.readings, expenses)
}

internal fun RiderStore.training(owner: Int, c: SeasonChange? = null) = account(owner, c != null) {
    val (version, plan) = season(owner)
    val phone = phoneLogs(owner)
    val outings = outings(owner)
    if (c == null) return@account view(owner, version, plan, phone, outings)
    if (c.action != "finish" && c.revision != version) throw PersonalRideConflict()
    val records by lazy { plan.records(phone) }
    val equipment by lazy { plan.equipment(motorcycles(owner), records) }
    val updated = when (c.action) {
        "goal", "week", "session" -> plan.schedule(c, outings)
        "removeSession", "feeling" -> plan.editSession(c)
        "finish" -> finish(owner, plan, c)
        "bike", "adjust" -> {
            val profile = Json.decodeFromJsonElement<SeasonBike>(requireNotNull(c.bike))
            if (c.action == "bike") plan.setCycle(profile) else {
                val current = equipment.find { it.key == profile.key } ?: throw PersonalRideMissing()
                adjust(owner, plan, current, records)
            }
        }
        "reading", "removeReading" -> plan.reading(c, equipment)
        "part", "move", "retire", "service" -> plan.parts(c, equipment)
        else -> throw IllegalArgumentException()
    }
    if (updated !== plan) save(owner, updated)
    view(owner, if (updated === plan) version else version + 1, updated, phone, outings)
}

private fun FitActivity.preview(plan: SeasonPlan, phone: List<SportRecord>, digest: String): FitPreview {
    val saved = plan.imports.firstOrNull { it.digest == digest }?.record
    val record = saved ?: SportRecord("f:${plan.next}", device ?: "Activité FIT", activity, start, seconds, meters,
        indoor = indoor, device = device, source = "fit")
    val matches = plan.records(phone).filter {
        it.selected && it.key != record.key && it.indoor == indoor && (it.activity == "moto") == (activity == "moto") && abs(start - it.start) <= 900000L
    }
    return FitPreview(record, matches, samples, saved != null)
}

internal fun ByteArray.fitDigest(): String = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(this))

internal fun RiderStore.previewFit(owner: Int, ride: FitActivity, digest: String) = account(owner) {
    ride.preview(season(owner).second, phoneLogs(owner), digest)
}

internal fun RiderStore.importFit(owner: Int, ride: FitActivity, digest: String, revision: Int, replace: String?) =
    account(owner, lock = true) {
        val (version, plan) = season(owner)
        val phone = phoneLogs(owner)
        val draft = ride.preview(plan, phone, digest)
        if (draft.duplicate) return@account view(owner, version, plan, phone, outings(owner))
        if (revision != version) throw PersonalRideConflict()
        val twin = replace?.let { key -> draft.matches.find { it.key == key } ?: throw PersonalRideConflict() }
        val record = draft.record.copy(bike = twin?.bike, electric = twin?.electric ?: false,
            load = twin?.load ?: 0.0, session = twin?.session)
        require(plan.imports.size < 2000)
        val updated = plan.copy(next = plan.next + 1, imports = plan.imports + Imported(digest, record, replace))
        saveSamples(owner, record.key, ride.samples)
        save(owner, updated)
        view(owner, version + 1, updated, phone, outings(owner))
    }
