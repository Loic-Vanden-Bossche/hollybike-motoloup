package hollybike.api.services.club

import hollybike.api.services.waitlist.Registration
import hollybike.api.types.user.EUserScope
import kotlinx.serialization.Serializable
import java.sql.Connection
import java.sql.PreparedStatement
import java.sql.ResultSet
import java.time.LocalDateTime
import java.time.ZoneOffset

internal class Denied : RuntimeException()
internal class Conflict(message: String) : RuntimeException(message)
internal fun allowed(value: Boolean) { if (!value) throw Denied() }
internal fun current(value: Boolean, reason: String = "La situation a changé. Actualisez la fiche.") {
    if (!value) throw Conflict(reason)
}

private fun PreparedStatement.bind(values: Array<out Any?>) =
    values.forEachIndexed { index, value -> setObject(index + 1, value) }

internal fun Connection.write(sql: String, vararg args: Any?) = prepareStatement(sql).use {
    it.bind(args)
    it.executeUpdate()
}

internal fun <T> Connection.rows(sql: String, vararg args: Any?, read: ResultSet.() -> T): List<T> =
    prepareStatement(sql).use {
        it.bind(args)
        it.executeQuery().use { r -> buildList { while (r.next()) add(r.read()) } }
    }

internal fun Connection.exists(sql: String, vararg args: Any?) = rows(sql, *args) { true }.isNotEmpty()
internal fun ResultSet.ms(column: Int) = getObject(column, LocalDateTime::class.java)?.toInstant(ZoneOffset.UTC)?.toEpochMilli()
internal fun String.clean(max: Int, min: Int = 1) = trim().also {
    require(it.length in min..max && it.none(Char::isISOControl))
}

@Serializable internal data class Person(val member: Int, val name: String)

internal class ClubLife private constructor(val db: Connection, val member: Int, val club: Int, val admin: Boolean) {
    companion object {
        fun open(db: Connection, member: Int): ClubLife = db.rows("""
            SELECT u.association,u.scope FROM users u JOIN associations a ON a.id_association=u.association
            WHERE u.id_user=? AND u.status=1 AND a.status=1
        """, member) { ClubLife(db, member, getInt(1), getInt(2) >= EUserScope.Admin.value) }.singleOrNull() ?: throw Denied()
    }

    // All changes to an outing use the same lock as check-in, transfers and the waiting list.
    fun outing(event: Int, moto: Boolean = false): Registration {
        val registration = Registration.lock(db, event) ?: throw Denied()
        allowed(db.exists("""
            SELECT 1 FROM events e WHERE e.id_event=? AND e.association=? AND (?=false OR e.activity='moto')
            AND NOT EXISTS (SELECT 1 FROM ride_coordination c WHERE c.event=e.id_event AND c.meal_only=?)
        """, event, club, moto, member))
        return registration
    }

    fun participants(event: Int) = db.rows("""
        SELECT u.id_user,u.username FROM event_participations p JOIN users u ON u.id_user=p."user"
        WHERE p.event=? AND p.is_joined AND u.association=? AND u.status=1 ORDER BY u.username,u.id_user
    """, event, club) { Person(getInt(1), getString(2)) }

    fun organizer(event: Int) = db.exists("""
        SELECT 1 FROM event_participations WHERE event=? AND "user"=? AND is_joined AND role=2
    """, event, member)
}
