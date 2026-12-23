package hollybike.api

import hollybike.api.services.roadbook.*
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import java.time.Instant

class RoadConditionsTest : FunSpec({
    val now = Instant.parse("2026-12-19T10:00:00Z").epochSecond
    fun record(extra: String, kind: String = "RoadOrCarriagewayOrLaneManagement") = """
        <situationRecord xsi:type="d:$kind">
            <situationRecordVersionTime>2026-12-18T11:00:00+01:00</situationRecordVersionTime>
            <validity><overallStartTime>2026-12-18T10:00:00Z</overallStartTime></validity>
            <generalPublicComment><value>Privé</value><commentType>internalNote</commentType></generalPublicComment>
            <generalPublicComment><value>Col fermé</value><commentType>description</commentType></generalPublicComment>
            <groupOfLocations>
                <pointCoordinates><latitude>45.4</latitude><longitude>6.1</longitude></pointCoordinates>
                <name><value>D213</value><tpegOtherPointDescriptorType>linkName</tpegOtherPointDescriptorType></name>
            </groupOfLocations>
            $extra
        </situationRecord>
    """
    val closed = "<roadOrCarriagewayOrLaneManagementType>closedPermanentlyForTheWinter</roadOrCarriagewayOrLaneManagementType>"
    val xml = """
        <data xmlns="urn:datex" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
          <payloadPublication><publicationTime>2026-12-19T11:00:00+01:00</publicationTime>
          <situation><confidentiality>noRestriction</confidentiality><informationStatus>real</informationStatus>
            ${record(closed)}
            ${record(closed + "<vehicleType>lorry</vehicleType>")}
            ${record(closed + "<validityStatus>suspended</validityStatus>")}
            ${record(closed + "<overallEndTime>2026-12-19T09:00:00Z</overallEndTime>")}
            ${record("<validPeriod><value>De nuit</value></validPeriod>", "MaintenanceWorks")}
            ${record("<weatherRelatedRoadConditionType>blackIce</weatherRelatedRoadConditionType>")}
          </situation></payloadPublication>
        </data>
    """.trimIndent()
    test("read public events, point order, validity, exclusions and published timestamps") {
        val result = readBulletin(xml.toByteArray())
        result.published shouldBe now
        result.notices.map { it.kind } shouldBe listOf("winter", "works", "ice")
        result.notices.first() shouldBe RoadNotice(
            "winter", listOf(listOf(6.1, 45.4)), "D213", "Col fermé", now - 86400, now - 86400, null
        )
        result.notices[1].details shouldBe "Col fermé · De nuit"
        shouldThrow<Exception> { readBulletin(("<!DOCTYPE data>" + xml).toByteArray()) }
        shouldThrow<Exception> { readBulletin(xml.replace("noRestriction", "restricted").toByteArray()) }
    }
    test("differentiate public queues, slow traffic, animal and motorcycle surface hazards") {
        val cases = listOf(
            record("<abnormalTrafficType>queuingTraffic</abnormalTrafficType>", "AbnormalTraffic"),
            record("<abnormalTrafficType>slowTraffic</abnormalTrafficType>", "AbnormalTraffic"),
            record("<abnormalTrafficType>unspecifiedAbnormalTraffic</abnormalTrafficType>", "AbnormalTraffic"),
            record("<nonWeatherRelatedRoadConditionType>looseChippings</nonWeatherRelatedRoadConditionType>"),
            record("<nonWeatherRelatedRoadConditionType>dieselOnRoad</nonWeatherRelatedRoadConditionType>"),
            record("", "AnimalPresenceObstruction"),
            record("<trafficStatus>freeFlow</trafficStatus>"),
            record("<trafficStatus>congested</trafficStatus><validityStatus>suspended</validityStatus>"),
        )
        val data = xml.replace("</situation>", cases.joinToString("") + "</situation>")
        readBulletin(data.toByteArray()).notices.drop(3).map { it.kind } shouldBe
            listOf("congestion", "slow", "gravel", "oil", "animals")
    }
    test("share concurrent downloads, back off on failure and never serve stale reports") {
        var calls = 0
        val traffic = RoadConditions { if (++calls == 1) xml.toByteArray() else error("offline") }
        coroutineScope {
            List(5) { async { traffic.current(now)?.published } }.awaitAll() shouldBe List(5) { now }
        }
        calls shouldBe 1
        traffic.current(now + 210)?.published shouldBe now
        traffic.current(now + 220)?.published shouldBe now
        calls shouldBe 2
        traffic.current(now + 3601) shouldBe null
        RoadConditions { xml.toByteArray() }.current(now + 3601) shouldBe null
    }
    test("the fastest route crossing the closure between vertices is rejected even on a fast leg") {
        val a = listOf(6.1, 45.38)
        val b = listOf(6.1, 45.42)
        val input = LegRequest(a, b, "fast", false, false, listOf(listOf(6.1, 45.4)))
        val direct = Candidate(listOf(a, b), 4400.0, 300.0, .3)
        val bypass = Candidate(listOf(a, listOf(6.12, 45.4), b), 5800.0, 440.0, .3)
        val planner = RoadbookPlanner({ _, v -> if (v == Variant.Secondary) bypass else direct }, { null })
        planner.plan(input)?.shape shouldBe bypass.shape
        planner.plan(input.copy(avoid = emptyList()))?.shape shouldBe direct.shape
        planner.plan(input.copy(avoid = listOf(a))) shouldBe null
        input.copy(avoid = listOf(listOf(0.0, 100.0))).valid() shouldBe false
        input.copy(avoid = List(9) { a }).valid() shouldBe false
    }
})
