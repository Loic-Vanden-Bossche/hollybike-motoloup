package hollybike.api.services

import hollybike.api.services.trip.TripConflict
import hollybike.api.services.trip.TripDenied
import hollybike.api.services.voyage.voyageAccess
import hollybike.api.types.expense.*
import java.sql.Connection

internal fun Connection.benefits(event: Int, user: Int): List<Benefit> {
    // Events without a trip (including single-day events) still use the same balance screen.
    prepareStatement("SELECT 1 FROM event_voyages WHERE event=?").use {
        it.setInt(1, event)
        if (!it.executeQuery().use { r -> r.next() }) return emptyList()
    }
    val trip = try { voyageAccess(event, user) } catch (_: TripDenied) { return emptyList() }
    if (!trip.manager) return emptyList()
    val days = trip.days.associateBy { it.id }
    return trip.services.sortedBy { it.start }.mapNotNull { service ->
        val day = days[service.day] ?: return@mapNotNull null
        Benefit(service.id, service.day, day.date, service.name, service.kind, trip.attending[service.id].orEmpty())
    }
}

internal fun Connection.lockPayments(event: Int) {
    prepareStatement("SELECT id_event FROM events WHERE id_event=? FOR UPDATE").use {
        it.setInt(1, event)
        it.executeQuery().close()
    }
}

internal fun Connection.payments(event: Int): List<Payment> =
    prepareStatement("""
        SELECT id,sender,recipient,amount,sent,received FROM expense_payments
        WHERE event=? AND NOT cancelled ORDER BY sent DESC,id DESC
    """).use {
        it.setInt(1, event)
        it.executeQuery().use { r -> buildList {
            while (r.next()) add(Payment(r.getInt(1), r.getInt(2), r.getInt(3), r.getInt(4),
                r.getLong(5), r.getObject(6) as Long?))
        } }
    }

internal fun Connection.recordPayment(event: Int, change: PaymentChange, bill: ExpenseStatement) {
    val now = System.currentTimeMillis()
    if (bill.members.none { it.id == bill.me && it.active }) throw TripDenied()
    when (change.action) {
        "send" -> {
            val to = requireNotNull(change.to)
            val cents = requireNotNull(change.amount)
            val at = requireNotNull(change.at)
            val request = requireNotNull(change.requestId)
            require(request.matches(Regex("[a-zA-Z0-9_-]{12,100}")) && at in 946684800000L..now && cents > 0)
            prepareStatement("""
                SELECT recipient,amount,sent,cancelled FROM expense_payments
                WHERE event=? AND sender=? AND request_id=?
            """).use {
                it.setInt(1, event)
                it.setInt(2, bill.me)
                it.setString(3, request)
                it.executeQuery().use { r ->
                    if (r.next()) {
                        if (r.getInt(1) != to || r.getInt(2) != cents || r.getLong(3) != at || r.getBoolean(4))
                            throw TripConflict()
                        return
                    }
                }
            }
            if (bill.members.none { it.id == to && it.active } ||
                bill.suggestions.none { it.from == bill.me && it.to == to && it.amount >= cents }) throw TripConflict()
            prepareStatement("""
                INSERT INTO expense_payments(event,sender,recipient,amount,sent,request_id) VALUES (?,?,?,?,?,?)
            """).use {
                it.setInt(1, event)
                it.setInt(2, bill.me)
                it.setInt(3, to)
                it.setInt(4, cents)
                it.setLong(5, at)
                it.setString(6, request)
                it.executeUpdate()
            }
        }
        "receive", "cancel" -> {
            val entry = bill.payments.find { it.id == change.id } ?: throw TripConflict()
            val receive = change.action == "receive"
            if (bill.me != (if (receive) entry.to else entry.from)) throw TripDenied()
            if (entry.received != null) {
                if (receive) return
                throw TripConflict()
            }
            val sql = if (receive) "received=?" else "cancelled=?"
            prepareStatement("UPDATE expense_payments SET $sql WHERE event=? AND id=? AND received IS NULL AND NOT cancelled").use {
                if (receive) it.setLong(1, now) else it.setBoolean(1, true)
                it.setInt(2, event)
                it.setInt(3, entry.id)
                if (it.executeUpdate() != 1) throw TripConflict()
            }
        }
        else -> throw IllegalArgumentException()
    }
}
