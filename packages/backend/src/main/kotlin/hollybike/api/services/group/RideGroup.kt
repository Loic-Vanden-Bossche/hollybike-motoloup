package hollybike.api.services.group

import hollybike.api.types.event.EEventStatus
import kotlinx.serialization.Serializable

@Serializable
internal data class RideMember(
    val id: Int,
    val name: String,
    val organizer: Boolean,
    val pace: String,
    val duty: String,
    val pilot: Int?,
    val attendance: String,
    val arrival: Long?,
    val signal: String?,
    val reported: Long?,
    val branch: Int? = null,
    val branchDuty: String? = null,
)

@Serializable
internal data class GroupChange(
    val action: String,
    val target: Int? = null,
    val pace: String? = null,
    val duty: String? = null,
    val pilot: Int? = null,
    val replace: Int? = null,
    val value: String? = null,
    val minutes: Int? = null,
)

internal class GroupDenied : RuntimeException()
internal class GroupConflict : RuntimeException()

@Serializable
internal data class RideGroup(
    val self: Int,
    val phase: EEventStatus,
    val start: Long,
    val now: Long,
    val members: List<RideMember>,
    val finish: Long? = null,
    val originalFinish: Long? = null,
    val sharingUntil: Long? = null,
) {
    // All times on the wire are Unix milliseconds. A missing check-in is
    // deliberately distinct from a delay reported by the rider.
    fun change(command: GroupChange): RideGroup {
        val caller = members.find { it.id == self } ?: throw GroupDenied()
        if (phase !in setOf(EEventStatus.Pending, EEventStatus.Scheduled, EEventStatus.Now)) throw GroupDenied()
        return when (command.action) {
            "assign" -> {
                if (!caller.organizer) throw GroupDenied()
                assign(command)
            }
            "attendance" -> {
                if (phase == EEventStatus.Pending) throw GroupDenied()
                val id = command.target ?: self
                if (id != self && (!caller.organizer || command.value == "late")) throw GroupDenied()
                val target = members.find { it.id == id } ?: throw GroupConflict()
                val attendance = requireNotNull(command.value)
                require(attendance in setOf("here", "pending", "late"))
                val arrival = if (attendance == "late") {
                    val delay = requireNotNull(command.minutes)
                    require(delay in 1..180)
                    maxOf(now, start) + delay * 60_000L
                } else {
                    require(command.minutes == null)
                    null
                }
                updated(target.copy(attendance = attendance, arrival = arrival))
            }
            "signal" -> {
                if (phase != EEventStatus.Now || command.target != null) throw GroupDenied()
                val signal = requireNotNull(command.value)
                require(signal in setOf("ok", "pause", "fuel", "mechanical", "meet", "clear"))
                updated(caller.copy(
                    signal = signal.takeUnless { it == "clear" },
                    reported = now.takeUnless { signal == "clear" },
                ))
            }
            else -> throw IllegalArgumentException()
        }
    }

    private fun updated(member: RideMember) =
        copy(members = members.map { if (it.id == member.id) member else it })

    private fun assign(command: GroupChange): RideGroup {
        val target = members.find { it.id == command.target } ?: throw GroupConflict()
        val duty = requireNotNull(command.duty)
        require(duty in setOf("rider", "lead", "sweep"))
        val pace = if (command.pilot != null) {
            require(command.pilot != target.id && duty == "rider")
            val driver = members.find { it.id == command.pilot } ?: throw GroupConflict()
            if (driver.pilot != null || members.any { it.pilot == target.id ||
                    it.pilot == driver.id && it.id != target.id }) throw GroupConflict()
            driver.pace
        } else {
            requireNotNull(command.pace).also { require(it in setOf("main", "easy", "steady", "brisk")) }
        }
        // A transfer must explicitly name the former holder. Never silently
        // demote somebody another organizer has just appointed.
        val former = members.find { it.id != target.id && it.pace == pace && duty != "rider" && it.duty == duty }
        if (former?.id != command.replace) throw GroupConflict()
        return copy(members = members.map {
            when {
                it.id == target.id -> it.copy(pace = pace, duty = duty, pilot = command.pilot)
                it.id == former?.id -> it.copy(duty = "rider")
                it.pilot == target.id -> it.copy(pace = pace)
                else -> it
            }
        })
    }
}
