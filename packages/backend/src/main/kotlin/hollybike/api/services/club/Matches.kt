package hollybike.api.services.club

import hollybike.api.services.group.readCoordination
import hollybike.api.services.group.joinCrew
import hollybike.api.services.notifications.insertNotice
import hollybike.api.services.waitlist.Registration
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.websocket.ClubNotification
import kotlinx.serialization.Serializable
import java.sql.Connection
import kotlin.math.abs

@Serializable internal data class MatchChange(
    val action: String, val member: Int? = null, val pairId: Int? = null, val text: String = "",
    val sector: String = "", val outbound: Int? = null, val back: Int? = null,
    val place: String = "", val time: Long? = null,
)
@Serializable internal data class PairMessage(val name: String, val text: String, val at: Long)
@Serializable internal data class Welcome(
    val first: Boolean, val requested: Boolean, val volunteer: Boolean, val place: String?, val time: Long?,
    val waiting: List<Person>, val partner: Person?, val messages: List<PairMessage>, val pairId: Int?,
)
@Serializable internal data class Listing(
    val member: Int, val name: String, val sector: String, val outbound: Int, val back: Int?, val offer: Boolean,
) {
    fun compatible(other: Listing) = offer != other.offer && sector.equals(other.sector, true) &&
        abs(outbound - other.outbound) <= 60 && when {
            back == null -> other.back == null
            other.back == null -> false
            else -> abs(back - other.back) <= 60
        }
}
@Serializable internal data class SaddlePair(val other: Listing, val state: String, val messages: List<PairMessage>)
@Serializable internal data class Saddles(
    val joined: Boolean, val canOffer: Boolean, val canSearch: Boolean, val mine: Listing?,
    val matches: List<Listing>, val pair: SaddlePair?, val pairId: Int?,
)

internal fun Connection.leaveClubActivities(event: Int, member: Int) {
    // A confirmed offer must not re-open automatically after either person leaves.
    write("""
        DELETE FROM club_listings l USING club_pairs p
        WHERE l.event=? AND l.event=p.event AND l.kind=p.kind AND l.kind='saddle' AND p.state='confirmed'
        AND ? IN (p.provider,p.recipient) AND l.member IN (p.provider,p.recipient)
    """, event, member)
    write("DELETE FROM club_listings WHERE event=? AND member=?", event, member)
    write("DELETE FROM rally_members WHERE event=? AND member=?", event, member)
    write("UPDATE rally_steps SET volunteer=NULL WHERE event=? AND volunteer=?", event, member)
}

private data class Link(val id: Int, val provider: Int, val recipient: Int, val state: String) {
    fun other(member: Int) = if (member == provider) recipient else provider
}

private class Exchange(val user: ClubLife, val ride: Registration, val kind: String) {
    val event = ride.event
    val db = user.db
    val me = user.member

    fun link() = db.rows("""
        SELECT id,provider,recipient,state FROM club_pairs
        WHERE event=? AND kind=? AND (provider=? OR recipient=?)
    """, event, kind, me, me) { Link(getInt(1), getInt(2), getInt(3), getString(4)) }.singleOrNull()

    fun messages(link: Link?) = if (link == null) emptyList() else db.rows("""
        SELECT u.username,m.body,m.sent FROM pair_messages m JOIN users u ON u.id_user=m.sender
        WHERE m.pair=? ORDER BY m.id DESC LIMIT 100
    """, link.id) { PairMessage(getString(1), getString(2), getLong(3)) }.reversed()

    fun notify(member: Int) {
        val subject = if (kind == "saddle") "Bourse aux selles" else "Accueil"
        db.insertNotice(member, ClubNotification(ride.name, "$subject · Consultez votre échange privé.", event, ride.start,
            if (kind == "saddle") "saddles" else "welcome"))
    }

    fun connect(provider: Int, recipient: Int, state: String) {
        current(!db.exists("""
            SELECT 1 FROM club_pairs WHERE event=? AND kind=? AND (provider=? OR recipient=?)
        """, event, kind, provider, recipient))
        db.write("INSERT INTO club_pairs(event,kind,provider,recipient,state) VALUES(?,?,?,?,?)",
            event, kind, provider, recipient, state)
        notify(if (me == provider) recipient else provider)
    }

    fun remove(member: Int) {
        db.write("DELETE FROM club_listings WHERE event=? AND member=? AND kind=?", event, member, kind)
    }

    fun message(link: Link?, change: MatchChange) {
        allowed(link != null)
        val pair = requireNotNull(link)
        db.write("INSERT INTO pair_messages(pair,sender,body,sent) VALUES(?,?,?,?)", pair.id, me, change.text.clean(500), ride.now)
        notify(pair.other(me))
    }

    fun clearIneligible() {
        db.write("""
            DELETE FROM club_listings l WHERE l.event=? AND l.kind=? AND NOT EXISTS (
                SELECT 1 FROM users u WHERE u.id_user=l.member AND u.status=1 AND u.association=?
                AND NOT EXISTS (SELECT 1 FROM ride_coordination c WHERE c.event=l.event AND c.meal_only=u.id_user)
                AND ((l.kind='saddle' AND NOT l.offer) OR EXISTS (
                    SELECT 1 FROM event_participations p WHERE p.event=l.event AND p."user"=l.member AND p.is_joined
                ))
            )
        """, event, kind, user.club)
    }
}

internal fun ClubLife.welcome(event: Int, change: MatchChange?): Welcome {
    val ride = outing(event)
    val participants = participants(event).associateBy { it.member }
    allowed(member in participants && ride.phase in listOf(EEventStatus.Scheduled, EEventStatus.Now))
    val first = !db.exists("""
        SELECT 1 FROM event_participations p JOIN events e ON p.event=e.id_event
        WHERE p."user"=? AND p.is_joined AND e.association=? AND e.id_event<>? AND e.status IN (2,4,5)
        AND e.start_date_time < (SELECT start_date_time FROM events WHERE id_event=?)
    """, member, club, event, event)
    val exchange = Exchange(this, ride, "welcome")
    exchange.clearIneligible()
    val before = exchange.link()
    if (change != null) {
        current(change.pairId == before?.id)
        when (change.action) {
            "request", "volunteer" -> {
                current(before == null)
                val offer = change.action == "volunteer"
                allowed(offer || first)
                val place = if (offer) change.place.clean(120) else null
                val at = if (offer) requireNotNull(change.time) else null
                if (at != null) require(at in (ride.start - 86400000)..(ride.start + 3600000))
                exchange.remove(member)
                db.write("INSERT INTO club_listings(event,member,kind,offer,place,meeting) VALUES(?,?,'welcome',?,?,?)",
                    event, member, offer, place, at)
            }
            "accept" -> {
                allowed(db.exists("SELECT 1 FROM club_listings WHERE event=? AND member=? AND kind='welcome' AND offer", event, member))
                val target = requireNotNull(change.member)
                current(target != member && db.exists(
                    "SELECT 1 FROM club_listings WHERE event=? AND member=? AND kind='welcome' AND NOT offer", event, target))
                exchange.connect(member, target, "confirmed")
            }
            "change", "relay", "cancel" -> {
                if (change.action == "change") allowed(before?.recipient == member)
                if (change.action == "relay") allowed(before?.provider == member)
                if (before != null) exchange.notify(before.other(member))
                if (change.action == "change") {
                    db.write("DELETE FROM club_pairs WHERE id=?", requireNotNull(before).id)
                } else exchange.remove(member)
            }
            "message" -> exchange.message(before, change)
            else -> throw IllegalArgumentException()
        }
    }
    val link = exchange.link()
    val info = db.rows("""
        SELECT offer, place, meeting FROM club_listings WHERE event=? AND member=? AND kind='welcome'
    """, event, link?.provider ?: member) { Triple(getBoolean(1), getString(2), getObject(3) as Long?) }.singleOrNull()
    val volunteer = info?.first == true && link?.recipient != member
    val waiting = if (!volunteer || link != null) emptyList() else db.rows("""
        SELECT member FROM club_listings l WHERE event=? AND kind='welcome' AND NOT offer
        AND NOT EXISTS(SELECT 1 FROM club_pairs p WHERE p.event=l.event AND p.kind=l.kind AND p.recipient=l.member)
        ORDER BY member
    """, event) { getInt(1) }.mapNotNull { participants[it] }
    return Welcome(first, info != null && !volunteer, volunteer, info?.second, info?.third, waiting,
        participants[link?.other(member)], exchange.messages(link), link?.id)
}

internal fun ClubLife.saddles(event: Int, change: MatchChange?): Saddles {
    val ride = outing(event, true)
    allowed(ride.phase == EEventStatus.Scheduled)
    val exchange = Exchange(this, ride, "saddle")
    exchange.clearIneligible()
    val coordination = db.readCoordination(event)
    fun branch(id: Int) = coordination.branches.firstOrNull { id in it.members }
    // A public, directly bookable seat cannot simultaneously be offered for a private agreement.
    val drivers = ride.privateDrivers().filter { driver ->
        branch(driver.id)?.let { it.activity == "moto" && it.closed == null } ?: true
    }.associateBy { it.id }
    val joined = participants(event).any { it.member == member }
    val canSearch = !joined && !db.exists("SELECT 1 FROM event_waitlist WHERE event=? AND member=?", event, member)
    val eligible = db.rows("""
        SELECT l.member,u.username,l.place,l.outbound,l.back,l.offer,p.is_joined,m.pilot,d."user",b.state,
            EXISTS(SELECT 1 FROM event_waitlist w WHERE w.event=l.event AND w.member=l.member),b.provider
        FROM club_listings l JOIN users u ON u.id_user=l.member
        LEFT JOIN event_participations p ON p.event=l.event AND p."user"=l.member
        LEFT JOIN event_ride_members m ON m.participation=p.id_participation
        LEFT JOIN event_participations d ON d.id_participation=m.pilot
        LEFT JOIN club_pairs b ON b.event=l.event AND b.kind=l.kind AND (b.provider=l.member OR b.recipient=l.member)
        WHERE l.event=? AND l.kind='saddle' ORDER BY l.member
    """, event) {
        val listing = Listing(getInt(1), getString(2), getString(3), getInt(4), getObject(5) as Int?, getBoolean(6))
        val valid = when {
            getString(10) == "confirmed" -> listing.offer || getBoolean(7) && getInt(9) == getInt(12)
            listing.offer -> listing.member in drivers
            else -> !getBoolean(7) && !getBoolean(11)
        }
        listing to valid
    }
    for ((entry, valid) in eligible) if (!valid) exchange.remove(entry.member)
    val listings = eligible.filter { it.second }.associate { it.first.member to it.first }
    val before = exchange.link()
    val own = listings[member]
    if (change != null) {
        current(change.pairId == before?.id)
        when (change.action) {
            "offer", "search" -> {
                current(before == null)
                val offer = change.action == "offer"
                allowed(if (offer) member in drivers else canSearch)
                val sector = change.sector.clean(48, 2)
                require(sector.any { it.isLetter() } && sector.all { it.isLetter() || it in " -'’" })
                val out = requireNotNull(change.outbound)
                require(out in 0..1439 && (change.back == null || change.back in 0..1439))
                exchange.remove(member)
                db.write("INSERT INTO club_listings(event,member,kind,offer,place,outbound,back) VALUES(?,?,'saddle',?,?,?,?)",
                    event, member, offer, sector, out, change.back)
            }
            "request" -> {
                val other = listings[change.member] ?: throw Conflict("Cette annonce a été retirée.")
                current(own != null && own.compatible(other))
                if (other.offer) exchange.connect(other.member, member, "requested")
                else exchange.connect(member, other.member, "requested")
            }
            "message" -> exchange.message(before, change)
            "cancel" -> {
                current(before?.state != "confirmed", "Utilisez la désinscription pour quitter le binôme.")
                if (before == null) exchange.remove(member)
                else {
                    db.write("DELETE FROM club_pairs WHERE id=?", before.id)
                    exchange.notify(before.other(member))
                }
            }
            "accept" -> {
                allowed(before?.provider == member)
                current(requireNotNull(before).state == "requested")
                db.write("UPDATE club_pairs SET state='accepted' WHERE id=?", before.id)
                exchange.notify(before.recipient)
            }
            "confirm" -> {
                allowed(before?.recipient == member)
                current(requireNotNull(before).state == "accepted" && canSearch)
                val driver = drivers[before.provider] ?: throw Conflict("Le pilote n’est plus disponible.")
                ride.confirmPassenger(member, driver)
                db.joinCrew(event, driver.id, member, ride.now)
                db.write("UPDATE club_pairs SET state='confirmed' WHERE id=?", before.id)
                exchange.notify(driver.id)
            }
            else -> throw IllegalArgumentException()
        }
        return saddles(event, null)
    }
    val busy = db.rows("SELECT provider,recipient FROM club_pairs WHERE event=? AND kind='saddle'", event) {
        listOf(getInt(1), getInt(2))
    }.flatten().toSet()
    val matches = if (own == null || before != null) emptyList() else listings.values.filter {
        it.member !in busy && own.compatible(it)
    }.sortedBy { abs(it.outbound - own.outbound) }
    val pair = before?.let { SaddlePair(listings.getValue(it.other(member)), it.state, exchange.messages(it)) }
    return Saddles(joined, member in drivers, canSearch, own, matches, pair, before?.id)
}
