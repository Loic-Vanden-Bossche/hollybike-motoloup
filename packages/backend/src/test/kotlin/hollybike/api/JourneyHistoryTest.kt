package hollybike.api

import hollybike.api.repository.UsersJourneys
import hollybike.api.repository.userJourneyMapper
import hollybike.api.services.journey.historyOrder
import hollybike.api.services.journey.searchWords
import hollybike.api.utils.search.Sort
import hollybike.api.utils.search.getSearchParam
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.ktor.http.Parameters
import org.jetbrains.exposed.v1.core.SortOrder

class JourneyHistoryTest : FunSpec({
    fun params(vararg sorts: String, query: String? = null) = Parameters.build {
        for (sort in sorts) append("sort", sort)
        if (query != null) append("query", query)
    }.getSearchParam(userJourneyMapper)

    val tie = Sort(UsersJourneys.id, SortOrder.DESC)
    test("default and explicit metric orders break ties and put missing measurements last") {
        params().historyOrder() shouldBe listOf(Sort(UsersJourneys.createdAt, SortOrder.DESC_NULLS_LAST), tie)
        params("total_distance.desc", "total_time.asc", "total_elevation_gain.desc").historyOrder() shouldBe listOf(
            Sort(UsersJourneys.totalDistance, SortOrder.DESC_NULLS_LAST),
            Sort(UsersJourneys.totalTime, SortOrder.ASC_NULLS_LAST),
            Sort(UsersJourneys.totalElevationGain, SortOrder.DESC_NULLS_LAST),
            tie
        )
        params("created_at.asc").historyOrder() shouldBe listOf(Sort(UsersJourneys.createdAt, SortOrder.ASC_NULLS_LAST), tie)
    }

    test("search keeps punctuation literal and skips duplicate words and empty input") {
        params(query = "  L'été   col\t100%_  col ").searchWords() shouldBe listOf("L'été", "col", "100%_")
        params(query = " \t ").searchWords() shouldBe emptyList<String>()
        params().searchWords() shouldBe emptyList<String>()
    }
})
