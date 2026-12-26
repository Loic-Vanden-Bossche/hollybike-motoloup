package hollybike.api.services.journey

import hollybike.api.database.lower
import hollybike.api.database.unaccent
import hollybike.api.exceptions.BadRequestException
import hollybike.api.repository.*
import hollybike.api.types.event.participation.TUserJourney
import hollybike.api.types.lists.TLists
import hollybike.api.utils.search.SearchParam
import hollybike.api.utils.search.Sort
import hollybike.api.utils.search.applyParam
import org.jetbrains.exposed.v1.core.*
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.andWhere
import org.jetbrains.exposed.v1.jdbc.select
import org.jetbrains.exposed.v1.jdbc.transactions.transaction

internal class JourneyHistory(private val db: Database) {
    fun page(caller: User, user: Int, params: SearchParam): TLists<TUserJourney> = transaction(db) {
        if (params.page < 0 || params.perPage < 1) throw BadRequestException("Pagination invalide")

        // Join only the recorded step, keeping older rides with no event or step.
        val rows = UsersJourneys
            .innerJoin(Users, { UsersJourneys.user }, { Users.id })
            .leftJoin(Events, { UsersJourneys.event }, { Events.id }, { Events.association eq Users.association })
            .leftJoin(EventJourneySteps, { UsersJourneys.eventJourneyStep }, { EventJourneySteps.id },
                { EventJourneySteps.event eq Events.id })
            .select(UsersJourneys.columns + listOf(Events.id, Events.name, EventJourneySteps.id, EventJourneySteps.name))
            .applyParam(params.copy(query = null, sort = emptyList()), pagination = false)
            .andWhere { (UsersJourneys.user eq user) and (Users.association eq caller.association.id) }

        // After a transfer the owner retains their history. Members of the
        // new club must not receive tracks from events in the previous one.
        if (user != caller.id.value) {
            rows.andWhere { UsersJourneys.event.isNull() or Events.id.isNotNull() }
        }

        // Use bound, literal words so that apostrophes, % and _ remain searchable.
        val terms = params.searchWords()
        if (terms.isNotEmpty()) {
            val names = lower(unaccent(CustomFunction<String>("concat_ws", TextColumnType(), stringParam(" "),
                UsersJourneys.name, Events.name, EventJourneySteps.name)))
            for (term in terms) rows.andWhere {
                CustomFunction<Int>("strpos", IntegerColumnType(), names, lower(unaccent(stringParam(term)))) greater 0
            }
        }

        val total = rows.count()
        val order = params.historyOrder().map { it.column to it.order }
        val items = rows.orderBy(*order.toTypedArray())
            .limit(params.perPage).offset(params.page.toLong() * params.perPage)
            .map { row ->
                TUserJourney(
                    UserJourney.wrapRow(row),
                    row.getOrNull(Events.name), row.getOrNull(EventJourneySteps.name),
                    row.getOrNull(Events.id)?.value, row.getOrNull(EventJourneySteps.id)?.value
                )
            }
        TLists(items, params, total)
    }
}

// Bound the number of SQL predicates. Keep the rest of a long query as a phrase.
internal fun SearchParam.searchWords(): List<String> =
    query.orEmpty().trim().split(Regex("\\s+"), limit = 16).filter(String::isNotEmpty).distinct()

internal fun SearchParam.historyOrder(): List<Sort> {
    val requested = sort.ifEmpty { listOf(Sort(UsersJourneys.createdAt, SortOrder.DESC)) }
    return requested.map {
        it.copy(order = if (it.order == SortOrder.ASC) SortOrder.ASC_NULLS_LAST else SortOrder.DESC_NULLS_LAST)
    } + Sort(UsersJourneys.id, SortOrder.DESC)
}
