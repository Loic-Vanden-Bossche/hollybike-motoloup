package com.hollybike.hollybike.auto

import android.content.Context
import androidx.car.app.model.CarIcon
import androidx.car.app.model.CarText
import androidx.car.app.model.DateTimeWithZone
import androidx.car.app.model.Distance
import androidx.car.app.navigation.model.Destination
import androidx.car.app.navigation.model.Maneuver
import androidx.car.app.navigation.model.NavigationTemplate
import androidx.car.app.navigation.model.RoutingInfo
import androidx.car.app.navigation.model.Step
import androidx.car.app.navigation.model.TravelEstimate
import androidx.car.app.navigation.model.Trip
import androidx.core.graphics.drawable.IconCompat
import com.hollybike.hollybike.GuideNotification
import java.util.TimeZone
import kotlin.math.roundToLong

internal fun Context.autoIcon(resource: Int): CarIcon =
    CarIcon.Builder(IconCompat.createWithResource(this, resource)).build()

internal fun maneuverType(direction: String) = when (direction) {
    "straight" -> Maneuver.TYPE_STRAIGHT
    "left" -> Maneuver.TYPE_TURN_NORMAL_LEFT
    "right" -> Maneuver.TYPE_TURN_NORMAL_RIGHT
    "sharpLeft" -> Maneuver.TYPE_TURN_SHARP_LEFT
    "sharpRight" -> Maneuver.TYPE_TURN_SHARP_RIGHT
    "bearLeft" -> Maneuver.TYPE_KEEP_LEFT
    "bearRight" -> Maneuver.TYPE_KEEP_RIGHT
    "merge" -> Maneuver.TYPE_MERGE_SIDE_UNSPECIFIED
    "turnBack" -> Maneuver.TYPE_U_TURN_LEFT
    // The phone doesn't infer an exit number from an unannotated GPX.
    "circle" -> Maneuver.TYPE_ROUNDABOUT_ENTER_CCW
    "finish" -> Maneuver.TYPE_DESTINATION
    else -> Maneuver.TYPE_UNKNOWN
}

private fun distance(meters: Double) = when {
    meters < 1000 -> Distance.create(meters.roundToLong().toDouble(), Distance.UNIT_METERS)
    meters < 10000 -> Distance.create((meters / 100).roundToLong() / 10.0, Distance.UNIT_KILOMETERS_P1)
    else -> Distance.create((meters / 1000).roundToLong().toDouble(), Distance.UNIT_KILOMETERS)
}

/** A single set of steps drives both host templates and the cluster. */
internal class AutoDirections(
    private val context: Context,
    private val ride: AutoRide,
    private val journal: String? = null,
) {
    private val now = System.currentTimeMillis()
    private fun step(direction: String, text: String, road: String? = null): Step {
        val arrow = Maneuver.Builder(maneuverType(direction))
            .setIcon(context.autoIcon(GuideNotification.turnIcon(direction))).build()
        return Step.Builder(if (ride.simulation) "Simulation · $text" else text).setManeuver(arrow).apply {
            if (road != null) setRoad(road)
        }.build()
    }

    private val current = if (ride.canGuide) step(ride.direction, ride.turn!!, ride.road) else null
    private val next = if (current != null && ride.nextDirection != null && ride.nextTurn != null &&
        ride.nextMeters != null && ride.nextMeters < 250 && ride.meters!! <= 600) {
        step(ride.nextDirection, ride.nextTurn)
    } else null

    private fun estimate(meters: Double, seconds: Long, status: String? = null): TravelEstimate {
        val eta = DateTimeWithZone.create(now + seconds * 1000, TimeZone.getDefault())
        return TravelEstimate.Builder(distance(meters), eta)
            .setRemainingTimeSeconds(seconds).apply {
                if (status != null) setTripText(CarText.create(status))
            }.build()
    }

    private val eta = if (current != null && ride.remaining != null && ride.seconds != null) {
        estimate(ride.remaining, ride.seconds, journal)
    } else null

    fun trip(): Trip {
        val trip = Trip.Builder()
        if (eta != null && current != null) {
            val title = if (ride.simulation) "Simulation" else "Arrivée"
            trip.addDestination(Destination.Builder().setName(title).build(), eta)
            fun until(meters: Double): TravelEstimate {
                val ratio = (meters / ride.remaining!!.coerceAtLeast(1.0)).coerceIn(0.0, 1.0)
                return estimate(meters, (ratio * ride.seconds!!).roundToLong())
            }
            trip.addStep(current, until(ride.meters!!))
            if (next != null) trip.addStep(next, until(ride.meters + ride.nextMeters!!))
        } else if (!ride.arrived) trip.setLoading(true)
        return trip.build()
    }

    fun apply(builder: NavigationTemplate.Builder) {
        if (current != null) {
            val routing = RoutingInfo.Builder().setCurrentStep(current, distance(ride.meters!!))
            if (next != null) routing.setNextStep(next)
            builder.setNavigationInfo(routing.build())
            eta?.let { builder.setDestinationTravelEstimate(it) }
        } else {
            val msg = androidx.car.app.navigation.model.MessageInfo.Builder(ride.status)
            if (ride.stale && !ride.arrived) msg.setText("Indications suspendues")
            else if (journal != null) msg.setText(journal)
            builder.setNavigationInfo(msg.build())
        }
    }
}
