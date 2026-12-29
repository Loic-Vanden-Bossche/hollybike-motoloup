@file:Suppress("DEPRECATION")

package com.hollybike.hollybike.auto

import android.content.Intent
import android.net.Uri
import android.os.Looper
import androidx.car.app.CarContext
import androidx.car.app.OnDoneCallback
import androidx.car.app.model.OnClickDelegate
import androidx.car.app.model.Row
import androidx.car.app.model.Template
import androidx.car.app.navigation.model.MapWithContentTemplate
import androidx.car.app.ScreenManager
import androidx.car.app.SessionInfo
import androidx.car.app.model.ListTemplate
import androidx.car.app.model.MessageTemplate
import androidx.car.app.model.SearchTemplate
import androidx.car.app.navigation.model.MessageInfo
import androidx.car.app.navigation.model.NavigationTemplate
import androidx.car.app.navigation.model.RoutingInfo
import androidx.car.app.testing.SessionController
import androidx.car.app.testing.TestCarContext
import androidx.car.app.testing.navigation.TestNavigationManager
import androidx.lifecycle.Lifecycle
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** Exercise real AndroidX template constraints and the host lifecycle, without
 * an account, Bluetooth or a live GPS/network provider. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class AutoHostTest {
    private lateinit var ctx: TestCarContext
    private lateinit var controller: SessionController
    private val screens get() = ctx.getCarService(ScreenManager::class.java)
    private val host get() = ctx.getCarService(TestNavigationManager::class.java)

    @Before fun connect() {
        ctx = TestCarContext.createCarContext(RuntimeEnvironment.getApplication())
        ctx.updateHandshakeInfo(androidx.car.app.HandshakeInfo("test.host", 5))
        val session = HollyBikeCarService().onCreateSession(SessionInfo.DEFAULT_SESSION_INFO)
        controller = SessionController(session, ctx, Intent())
        // SessionController 1.8 drives the public lifecycle only. The real
        // host starts the registry shared by ScreenManager and the session.
        ctx.lifecycleOwner.registry.currentState = Lifecycle.State.CREATED
        screens.push(session.onCreateScreen(Intent()))
        ctx.lifecycleOwner.registry.currentState = Lifecycle.State.RESUMED
    }

    @After fun disconnect() {
        ctx.lifecycleOwner.registry.currentState = Lifecycle.State.DESTROYED
        assertFalse(AutoConnection.connected)
    }

    @Test fun startOptionsAndSearchCannotReplaceAnActiveRide() {
        val home = screens.top.onGetTemplate() as ListTemplate
        assertEquals(5, home.singleList!!.items.size)
        assertEquals(3, (AutoLoops(ctx, false).onGetTemplate() as ListTemplate).singleList!!.items.size)
        val search = AutoSearch(ctx, false)
        search.onSearchSubmitted("45.1,6.1")
        assertEquals(1, (search.onGetTemplate() as SearchTemplate).itemList!!.items.size)
        val intent = Intent(CarContext.ACTION_NAVIGATE, Uri.parse("geo:45.1,6.1"))
        controller.session.onNewIntent(intent)
        shadowOf(Looper.getMainLooper()).idle()
        assertTrue(screens.top.onGetTemplate() is MessageTemplate)
        assertEquals(0, host.navigationStartedCount)
        AutoConnection.publish(AutoRide("1"))
        assertEquals(1, screens.stackSize)
        controller.session.onNewIntent(intent)
        shadowOf(Looper.getMainLooper()).idle()
        assertTrue(screens.top.onGetTemplate() is NavigationTemplate)
        assertEquals(1, host.navigationStartedCount)
        assertTrue(host.tripsSent.last().isLoading)
    }

    @Test fun turnsClusterAndEndOfGuidanceShareOneSession() {
        val active = AutoRide("1", route = listOf(AutoPoint(45.1, 6.1), AutoPoint(45.2, 6.2)),
            privateMode = false, direction = "right", turn = "Tournez à droite", meters = 75.0,
            nextDirection = "left", nextTurn = "Tournez à gauche", nextMeters = 55.0,
            seconds = 220L, remaining = 2150.0, fixTime = System.currentTimeMillis(), stale = false)
        AutoConnection.publish(active)
        val template = screens.top.onGetTemplate() as NavigationTemplate
        val nav = template.navigationInfo as RoutingInfo
        assertNotNull(nav.nextStep)
        assertEquals(4, template.mapActionStrip!!.actions.size)
        assertEquals(4, template.actionStrip!!.actions.size)
        val labels = template.actionStrip!!.actions.map { it.title.toString() }
        assertTrue("Arrêter le guidage" in labels)
        assertTrue("Trajet · Guidage seul" in labels)
        assertNotNull(template.destinationTravelEstimate)
        assertEquals("Guidage seul", template.destinationTravelEstimate!!.tripText.toString())
        assertEquals(2, host.tripsSent.last().steps.size)
        AutoConnection.publish(active.copy(fixTime = 0))
        val lost = screens.top.onGetTemplate() as NavigationTemplate
        assertTrue(lost.navigationInfo is MessageInfo)
        assertNull(lost.destinationTravelEstimate)
        assertTrue(host.tripsSent.last().isLoading)
        AutoConnection.publish(active.copy(direction = "finish", progress = 1.0))
        AutoConnection.publish(null)
        assertEquals(1, host.navigationStartedCount)
        assertEquals(1, host.navigationEndedCount)
        assertTrue(screens.top.onGetTemplate() is ListTemplate)
    }

    @Test fun freeMapNeverAcquiresNavigationFocus() {
        AutoConnection.publish(AutoRide("free", guided = false, privateMode = false))
        val template = screens.top.onGetTemplate() as NavigationTemplate
        assertNotNull(template.mapActionStrip)
        assertEquals(0, host.navigationStartedCount)
        assertTrue(host.tripsSent.isEmpty())
    }

    private fun tap(action: OnClickDelegate?) {
        checkNotNull(action).sendClick(object : OnDoneCallback {})
        shadowOf(Looper.getMainLooper()).idle()
    }

    private fun control(title: String) {
        val template = screens.top.onGetTemplate() as NavigationTemplate
        tap(template.actionStrip!!.actions.single { it.title.toString().substringBefore(" · ") == title }.onClickDelegate)
    }

    @Test fun addressErrorsCanRetryWhereasAnUnknownTownHasNoRows() {
        for (error in AddressError.entries) {
            var requests = 0
            val search = AutoSearch(ctx, false) { _, query, reply ->
                assertEquals("Valence", query.text)
                reply(if (++requests == 1) AutoMatches(error = error) else AutoMatches())
            }
            search.onSearchSubmitted("Valence")
            val first = (search.onGetTemplate() as SearchTemplate).itemList!!.items.first() as Row
            assertEquals(error.label, first.title.toString())
            tap(first.onClickDelegate)
            assertEquals(2, requests)
            val empty = (search.onGetTemplate() as SearchTemplate).itemList!!
            assertTrue(empty.items.isEmpty())
            assertTrue(empty.noItemsMessage.toString().contains("Précisez la ville"))
        }
    }

    private fun menu(): Template = when (val t = screens.top.onGetTemplate()) {
        is MapWithContentTemplate -> t.contentTemplate
        else -> t
    }

    private fun options() = (menu() as ListTemplate).singleList!!.items.filterIsInstance<Row>()

    @Test fun liveGroupAlertsAndUpcomingTurnTakePriority() {
        val riding = AutoRide("club", position = AutoPoint(45.1, 6.1), privateMode = false,
            direction = "left", turn = "À gauche", meters = 510.0, speed = 16.0,
            fixTime = System.currentTimeMillis(), stale = false, remaining = 1234.0,
            live = AutoLive(hasCrew = true, connected = true, riders = 4, lead = true,
                help = 1, alerts = listOf("Problème mécanique")))
        AutoConnection.publish(riding)
        control("Trajet")
        val group = options().first()
        assertTrue(group.texts.first().toString().contains("4 en direct"))
        tap(group.onClickDelegate)
        assertTrue((menu() as MessageTemplate).actions.isEmpty())
        AutoConnection.publish(riding.copy(meters = 110.0))
        assertEquals(1, screens.stackSize)
        control("Trajet")
        assertEquals(1, screens.stackSize)
        AutoConnection.publish(riding.copy(speed = 0.0))
        control("Trajet")
        tap(options().first().onClickDelegate)
        tap(options().first().onClickDelegate)
        assertEquals("Confirmer", (menu() as MessageTemplate).actions.single().title.toString())
        AutoConnection.publish(null)
        assertEquals(1, screens.stackSize)
    }

    @Test fun additionalSignalsFitTheGroupMenuAndRequireAnExplicitChoice() {
        AutoConnection.publish(AutoRide("club", position = AutoPoint(45.1, 6.1), privateMode = false,
            speed = 0.0, fixTime = System.currentTimeMillis(), stale = false,
            live = AutoLive(hasCrew = true, connected = true, riders = 4)))
        control("Trajet")
        tap(options().first().onClickDelegate)
        tap(options().single { it.title.toString() == "Autres signaux" }.onClickDelegate)
        tap(options().single { it.title.toString() == "Je vous rejoins au prochain arrêt" }.onClickDelegate)
        assertEquals("Confirmer", (menu() as MessageTemplate).actions.single().title.toString())
    }

    @Test fun planSelectionRequiresConfirmationOfTheDisplayedVersionAndEndsOnMovement() {
        val riding = AutoRide("club", position = AutoPoint(45.1, 6.1), privateMode = false,
            speed = 0.0, fixTime = System.currentTimeMillis(), stale = false,
            live = AutoLive(hasCrew = true, connected = true, riders = 4))
        AutoConnection.publish(riding)
        control("Trajet")
        tap(options().first().onClickDelegate)
        tap(options().single { it.title.toString() == "Regroupement et plan B" }.onClickDelegate)
        fun update(version: Int, confirmed: Boolean) = AutoConnection.tools("club", mapOf(
            "coordination" to mapOf("version" to version, "confirmed" to confirmed,
                "difference" to "Version $version · +12 min · Pont du Lac",
                "downloaded" to true, "updated" to 123456L, "briefing" to "Pause au pont")
        ))
        fun has(label: String) = options().any { it.title.toString() == label }
        update(4, false)
        assertTrue(has("Confirmer la version 4"))
        assertTrue(has("Écouter les changements"))
        assertFalse(has("Guider sur le plan B"))
        update(4, true)
        assertTrue(has("Guider sur le plan B"))
        update(5, false)
        assertFalse(has("Guider sur le plan B"))
        assertTrue(has("Confirmer la version 5"))
        AutoConnection.publish(riding.copy(speed = 3.0))
        assertEquals(1, screens.stackSize)
    }

    @Test fun movingMenusReturnToMapAndDoNotDelayUrgentAlerts() {
        val riding = AutoRide("club", position = AutoPoint(45.1, 6.1), privateMode = false,
            speed = 16.0, fixTime = System.currentTimeMillis(), stale = false,
            live = AutoLive(hasCrew = true, connected = true, riders = 2))
        AutoConnection.publish(riding)
        control("Trajet")
        assertEquals(2, screens.stackSize)
        shadowOf(Looper.getMainLooper()).idleFor(6, java.util.concurrent.TimeUnit.SECONDS)
        AutoConnection.publish(riding.copy(fixTime = System.currentTimeMillis()))
        shadowOf(Looper.getMainLooper()).idleFor(5, java.util.concurrent.TimeUnit.SECONDS)
        assertEquals(1, screens.stackSize)
        control("Trajet")
        AutoConnection.publish(riding.copy(fixTime = System.currentTimeMillis(),
            urgent = true, alert = "Problème mécanique"))
        assertEquals(1, screens.stackSize)
        assertEquals(1, host.navigationStartedCount)
    }

    @Test fun stationListBelongsToRideAndAnOldReplyCannotChangeTheRoute() {
        val ride = AutoRide("solo", position = AutoPoint(45.1, 6.1), privateMode = false,
            speed = 12.0, fixTime = System.currentTimeMillis(), stale = false)
        AutoConnection.publish(ride)
        control("Essence")
        val result = mapOf("fuel" to mapOf("status" to "ready", "type" to "SP98",
            "canAdd" to false, "stations" to listOf(mapOf("key" to "s1",
                "title" to "Station", "point" to listOf(6.11,45.11), "detail" to "2 km"))))
        AutoConnection.tools("other", result)
        assertTrue((menu() as ListTemplate).isLoading)
        AutoConnection.tools("solo", result)
        tap(options().single().onClickDelegate)
        assertTrue((menu() as MessageTemplate).actions.isEmpty())
        AutoConnection.publish(ride.copy(fixTime = 0))
        assertEquals(1, screens.stackSize)
        AutoConnection.publish(ride.copy(privateMode = true))
        val strip = (menu() as NavigationTemplate).actionStrip!!
        assertFalse(strip.actions.any { it.title.toString() == "Essence" })
    }
}
