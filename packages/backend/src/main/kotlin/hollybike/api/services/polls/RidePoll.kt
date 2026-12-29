package hollybike.api.services.polls

import kotlinx.serialization.Serializable

@Serializable
internal data class PollSlot(val start: Long, val finish: Long)

@Serializable
internal data class PollRide(val destination: String, val level: String, val cost: Int) {
    fun label() = when (level) {
        "easy" -> "Facile"
        "moderate" -> "Intermédiaire"
        "technical" -> "Technique"
        else -> throw IllegalArgumentException()
    }

    fun price() = "${cost / 100},${(cost % 100).toString().padStart(2, '0')} €"
}

@Serializable
internal data class PollQuestion(
    val title: String, val slots: List<PollSlot>, val rides: List<PollRide>, val note: String = "",
) {
    fun validate(now: Long) {
        require(title.isNotBlank() && title.length <= 100 && note.length <= 600)
        require(slots.size in 1..6 && slots.distinct().size == slots.size)
        require(slots.all { it.start > now && it.finish > it.start && it.finish < 4102444800000L })
        require(rides.size in 1..6 && rides.distinctBy { it.copy(destination = it.destination.trim().lowercase()) }.size == rides.size)
        for (ride in rides) {
            require(ride.destination.isNotBlank() && ride.destination.length <= 80 && ride.cost in 0..10000000)
            ride.label()
        }
    }

    // The question never changes after creation. A vote refers to an actual
    // date/ride pair, not the Cartesian product of two independent preferences.
    fun slot(id: Int) = slots[id % slots.size]
    fun ride(id: Int) = rides[id / slots.size]

    fun validate(answer: PollAnswer, now: Long) {
        require(answer.picks.distinct() == answer.picks)
        require(answer.maxCost == null || answer.maxCost >= 0)
        require(answer.picks.isNotEmpty() || (!answer.passenger && answer.maxCost == null))
        for (id in answer.picks) {
            require(id in 0 until slots.size * rides.size)
            require(answer.maxCost == null || ride(id).cost <= answer.maxCost)
            if (slot(id).start <= now) throw PollConflict()
        }
    }

    fun tally(answers: Collection<PollAnswer>): PollTally {
        val votes = IntArray(slots.size * rides.size)
        val guests = IntArray(votes.size)
        for (answer in answers) {
            for (id in answer.picks) {
                votes[id]++
                if (answer.passenger) guests[id]++
            }
        }
        val scores = votes.indices.map { PollScore(it, votes[it], guests[it]) }
            .sortedWith(compareByDescending<PollScore> { it.people }
                .thenByDescending { it.members }.thenBy { ride(it.id).cost }.thenBy { slot(it.id).start }.thenBy { it.id })
        return PollTally(answers.size, scores)
    }
}

@Serializable
internal data class PollAnswer(val picks: List<Int>, val maxCost: Int? = null, val passenger: Boolean = false)

@Serializable
internal data class PollScore(val id: Int, val members: Int, val guests: Int) {
    val people get() = members + guests
}

@Serializable
internal data class PollTally(val responses: Int, val scores: List<PollScore>)

@Serializable
internal data class PollChange(
    val action: String, val answer: PollAnswer? = null, val selected: Int? = null, val revision: Int? = null,
    val notify: Boolean = false,
)

@Serializable
internal data class PollSummary(
    val id: Int, val title: String, val author: String, val manager: Boolean, val open: Boolean,
    val answered: Boolean, val converted: Boolean, val dates: Int, val rides: Int,
)

@Serializable
internal data class PollView(
    val id: Int, val question: PollQuestion, val author: String, val manager: Boolean,
    val revision: Int, val now: Long, val open: Boolean, val mine: PollAnswer?, val tally: PollTally,
    val recommended: Int?, val selected: Int?, val event: Int?, val notify: Boolean,
)

internal class PollDenied : RuntimeException()
internal class PollConflict : RuntimeException()
