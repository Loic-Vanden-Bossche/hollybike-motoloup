@file:Suppress("DEPRECATION") // Header actions across Car App API 4+.

package com.hollybike.hollybike.auto

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.activity.OnBackPressedCallback
import androidx.car.app.AppManager
import androidx.car.app.CarAppService
import androidx.car.app.CarContext
import androidx.car.app.CarToast
import androidx.car.app.Screen
import androidx.car.app.Session
import androidx.car.app.SessionInfo
import androidx.car.app.model.Action
import androidx.car.app.model.ActionStrip
import androidx.car.app.model.Alert
import androidx.car.app.model.CarText
import androidx.car.app.model.CarColor
import androidx.car.app.model.ItemList
import androidx.car.app.model.ListTemplate
import androidx.car.app.model.Row
import androidx.car.app.model.Template
import androidx.car.app.navigation.NavigationManager
import androidx.car.app.navigation.NavigationManagerCallback
import androidx.car.app.navigation.model.MessageInfo
import androidx.car.app.navigation.model.NavigationTemplate
import androidx.car.app.validation.HostValidator
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import com.hollybike.hollybike.R
import com.hollybike.hollybike.tracking.TrackingForegroundService

class HollyBikeCarService : CarAppService() {
    override fun createHostValidator(): HostValidator = HostValidator.Builder(this)
        .addAllowedHosts(androidx.car.app.R.array.hosts_allowlist_sample).build()

    override fun onCreateSession(sessionInfo: SessionInfo): Session =
        if (sessionInfo.displayType == SessionInfo.DISPLAY_TYPE_CLUSTER) ClusterSession() else MotoSession()
}

private class MotoSession : Session() {
    private lateinit var home: AutoHome

    override fun onCreateScreen(intent: Intent): Screen {
        home = AutoHome(carContext, lifecycle)
        home.open(intent)
        return home
    }

    override fun onNewIntent(intent: Intent) = home.open(intent)

    override fun onCarConfigurationChanged(newConfiguration: Configuration) = home.refreshMap()
}

internal fun CarContext.message(text: String) {
    CarToast.makeText(this, text, CarToast.LENGTH_SHORT).show()
}

internal fun CarContext.withGps(guidance: Boolean, granted: () -> Unit) {
    val permissions = mutableListOf<String>()
    if (!hasPreciseGps()) {
        permissions.add(Manifest.permission.ACCESS_COARSE_LOCATION)
        permissions.add(Manifest.permission.ACCESS_FINE_LOCATION)
    }
    if (guidance && Build.VERSION.SDK_INT >= 33 &&
        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
        permissions.add(Manifest.permission.POST_NOTIFICATIONS)
    }
    if (permissions.isEmpty()) return granted()
    val hint = if (guidance) "le GPS précis et les notifications" else "le GPS précis"
    message("À l’arrêt, autorisez $hint sur le téléphone")
    requestPermissions(permissions) { _, rejected ->
        if (rejected.isEmpty() && hasPreciseGps()) granted()
        else message("Autorisation manquante sur le téléphone")
    }
}

/** Navigation survives changes of screen and a cable disconnect. Only a genuine
 * host stop or an explicit rider action ends the phone's foreground guidance. */
private class AutoHome(
    context: CarContext,
    private val session: Lifecycle,
) : Screen(context), NavigationManagerCallback, DefaultLifecycleObserver {
    private val main = Handler(Looper.getMainLooper())
    private val map = AutoMap(context)
    private val gps = AutoGps(context)
    private val manager = context.getCarService(NavigationManager::class.java)
    private val app = context.getCarService(AppManager::class.java)
    private var ride: AutoRide? = null
    private var navigating = false
    private var simulate = false
    private var lastAlert: String? = null
    private val tools = AutoRideTools(context, map) { station, owner ->
        update(null)
        screenManager.push(AutoPlan(carContext, simulate, station, owner = owner))
    }
    private val listener: (AutoRide?) -> Unit = { update(it) }
    private val stale = Runnable { ride?.let { update(it.at(System.currentTimeMillis())) } }
    private val back = object : OnBackPressedCallback(false) {
        override fun handleOnBackPressed() = update(null)
    }

    init {
        session.addObserver(this)
        app.setSurfaceCallback(map)
        manager.setNavigationManagerCallback(this)
        context.onBackPressedDispatcher.addCallback(this, back)
        AutoConnection.connect(listener, tools::feedback)
    }

    override fun onAutoDriveEnabled() {
        simulate = true
        invalidate()
    }

    override fun onStopNavigation() {
        navigating = false
        if (session.currentState == Lifecycle.State.DESTROYED) return
        ride?.takeIf { it.guided }?.let { TrackingForegroundService.current?.stopProjectedGuide(it.id) }
    }

    override fun onStart(owner: LifecycleOwner) {
        if (ride?.guided == false) startFree()
        refreshMap()
    }

    override fun onStop(owner: LifecycleOwner) {
        gps.close()
    }

    override fun onDestroy(owner: LifecycleOwner) {
        main.removeCallbacksAndMessages(null)
        gps.close()
        AutoConnection.disconnect(listener)
        tools.close()
        if (navigating) manager.navigationEnded()
        manager.clearNavigationManagerCallback()
        app.setSurfaceCallback(null)
        map.close()
    }

    fun refreshMap() = map.update(ride?.stationPreview(tools.preview), carContext.isDarkMode)

    fun open(intent: Intent) {
        if (intent.action != CarContext.ACTION_NAVIGATE && intent.action != "android.intent.action.NAVIGATE") return
        val query = AutoQuery.parse(intent.dataString)
        main.post {
            when {
                session.currentState == Lifecycle.State.DESTROYED -> return@post
                query == null -> carContext.message("Destination non reconnue")
                ride?.guided == true -> carContext.message("Terminez d’abord le guidage en cours")
                else -> {
                    if (ride != null) update(null)
                    screenManager.popToRoot()
                    if (query.point != null) {
                        screenManager.push(AutoPlan(carContext, simulate, AutoPlace(query.text, query.point)))
                    } else screenManager.push(AutoSearch(carContext, simulate, query))
                }
            }
        }
    }

    private fun update(value: AutoRide?) {
        val old = ride
        val now = System.currentTimeMillis()
        val data = value?.at(now)
        ride = data
        back.isEnabled = data?.guided == false
        main.removeCallbacks(stale)
        if (data != null && !data.stale && !data.arrived && data.fixTime != null) {
            main.postDelayed(stale, (data.fixTime + 10001 - now).coerceAtLeast(1))
        }
        if (data?.guided != false) gps.close()
        if (old?.id != data?.id && screenManager.stackSize > 1) screenManager.popToRoot()
        tools.update(data)
        refreshMap()
        if (data != null && data.guided && !data.arrived) {
            if (!navigating) {
                navigating = true
                manager.navigationStarted()
            }
            if (navigating) manager.updateTrip(AutoDirections(carContext, data).trip())
        } else if (navigating) {
            navigating = false
            manager.navigationEnded()
        }
        // Do not re-announce a hazard every time its distance changes.
        val alert = data?.alert
        val alertKey = alert?.substringBefore(" · ")
        if (alert != null && alertKey != lastAlert) {
            val shown = data.urgent && navigating && runCatching {
                if (carContext.carAppApiLevel < 5) false else {
                    app.showAlert(Alert.Builder(1, CarText.create(alert), 5000L).build())
                    true
                }
            }.getOrDefault(false)
            if (!shown) carContext.message(alert)
        } else if (lastAlert != null && alert == null) {
            runCatching { if (carContext.carAppApiLevel >= 5) app.dismissAlert(1) }.getOrNull()
        }
        lastAlert = alertKey
        // Free riding only updates the map, except on signal changes.
        if (data?.guided != false || old?.id != data.id || old.stale != data.stale) invalidate()
    }

    private fun startFree() {
        if (ride?.guided == true || !session.currentState.isAtLeast(Lifecycle.State.STARTED)) return
        val base = AutoRide("free", guided = false, privateMode = false, online = true)
        update(base)
        val active = gps.start { fix ->
            val point = fix.reliable() ?: return@start
            val age = (SystemClock.elapsedRealtimeNanos() - fix.elapsedRealtimeNanos) / 1000000
            update(base.copy(position = point, stale = false, status = "Balade libre",
                bearing = if (fix.hasBearing() && fix.speed >= 2) fix.bearing.toDouble() else ride?.bearing,
                speed = if (fix.hasSpeed()) fix.speed.toDouble() else null,
                fixTime = System.currentTimeMillis() - age))
        }
        if (!active) {
            update(null)
            carContext.message("Activez le GPS du téléphone à l’arrêt")
        }
    }

    override fun onGetTemplate(): Template {
        ride?.let { return guidance(it) }
        val items = ItemList.Builder()
        fun option(title: String, description: String, icon: Int, click: () -> Unit) {
            items.addItem(Row.Builder().setTitle(title).addText(description)
                .setImage(carContext.autoIcon(icon)).setOnClickListener { if (ride == null) click() }.build())
        }
        option("Destination", "Adresse ou lieu · rapide ou sinueux", R.drawable.ic_auto_search) {
            screenManager.push(AutoSearch(carContext, simulate))
        }
        option("Sortie du club", "Étape en cours · Groupe en direct", R.drawable.ic_auto_group) {
            screenManager.push(AutoTracks(carContext, simulate, club = true))
        }
        option("Boucle moto", "40, 80 ou 120 km autour de vous", R.drawable.ic_auto_route) {
            screenManager.push(AutoLoops(carContext, simulate))
        }
        option("Sorties téléchargées", "Suivre une étape hors connexion", R.drawable.ic_auto_download) {
            screenManager.push(AutoTracks(carContext, simulate))
        }
        val free = if (TrackingForegroundService.current?.recordingActive == true) "Journal actif" else "Sans enregistrement"
        option("Balade libre", "Carte en ligne · $free", R.drawable.ic_track_moto) {
            carContext.withGps(false) { if (screenManager.top === this) startFree() }
        }
        return ListTemplate.Builder().setTitle(if (simulate) "HollyBike · Simulation" else "HollyBike")
            .setHeaderAction(Action.APP_ICON).setSingleList(items.build()).build()
    }

    private fun guidance(data: AutoRide): Template {
        val strip = ActionStrip.Builder()
        fun control(label: String, icon: Int?, click: () -> Unit) {
            val button = Action.Builder().setTitle(label)
            if (icon != null) button.setIcon(carContext.autoIcon(icon))
            strip.addAction(button.setOnClickListener { if (ride?.id == data.id) click() }.build())
        }
        control(if (data.guided) "Arrêter le guidage" else "Retour", null) {
            val service = TrackingForegroundService.current
            if (data.guided) service?.stopProjectedGuide(data.id) else update(null)
            if (service?.recordingActive == true) carContext.message("Le journal continue sur le téléphone.")
        }
        if (data.guided && !data.arrived) {
            control(if (data.voice) "Couper la voix" else "Activer la voix",
                if (data.voice) R.drawable.ic_auto_mute else R.drawable.ic_auto_unmute) {
                TrackingForegroundService.current?.action(data.id, "voice")
            }
        }
        if (!data.arrived && !data.privateMode && !data.simulation) {
            control("Essence", R.drawable.ic_auto_fuel) { tools.fuel() }
        }
        if (data.guided) {
            control("Trajet · ${journalStatus(data.simulation)}", R.drawable.ic_auto_route) { tools.trip() }
        }
        val builder = NavigationTemplate.Builder().setActionStrip(strip.build())
            .setBackgroundColor(CarColor.createCustom(0xff006457.toInt(), 0xff134742.toInt()))
        if (!data.privateMode) {
            val controls = ActionStrip.Builder().addAction(Action.PAN)
            fun tool(icon: Int, click: () -> Unit) {
                controls.addAction(Action.Builder().setIcon(carContext.autoIcon(icon))
                    .setOnClickListener { click() }.build())
            }
            tool(R.drawable.ic_auto_plus) { map.zoom(1) }
            tool(R.drawable.ic_auto_minus) { map.zoom(-1) }
            tool(R.drawable.ic_auto_center, map::recenter)
            builder.setMapActionStrip(controls.build()).setPanModeListener { active ->
                if (!active) map.recenter()
            }
        }
        if (data.guided) {
            val level = runCatching { carContext.carAppApiLevel }.getOrDefault(4)
            val status = if (level >= 5) journalStatus(data.simulation) else null
            AutoDirections(carContext, data, status).apply(builder)
        } else if (data.stale) builder.setNavigationInfo(MessageInfo.Builder(data.status).build())
        return builder.build()
    }
}

/** API 6+ instruments have their own surface. They never own routing, a GPS
 * subscription, alerts or interactive menus. Keep only the map and active leg. */
private class ClusterSession : Session(), DefaultLifecycleObserver {
    private lateinit var map: AutoMap
    private var current: AutoRide? = null
    private val main = Handler(Looper.getMainLooper())
    private val expire = Runnable { draw(current) }
    private val render: (AutoRide?) -> Unit = { draw(it) }

    override fun onCreateScreen(intent: Intent): Screen {
        map = AutoMap(carContext)
        lifecycle.addObserver(this)
        carContext.getCarService(AppManager::class.java).setSurfaceCallback(map)
        AutoConnection.attachCluster(render)
        return object : Screen(carContext) {
            // The library requires a non-empty strip, ignored on cluster displays.
            override fun onGetTemplate(): Template = NavigationTemplate.Builder()
                .setActionStrip(ActionStrip.Builder().addAction(Action.Builder()
                    .setIcon(carContext.autoIcon(R.drawable.ic_auto_center))
                    .setOnClickListener { map.recenter() }.build()).build()).build()
        }
    }

    private fun draw(value: AutoRide?) {
        main.removeCallbacks(expire)
        val now = System.currentTimeMillis()
        val data = value?.at(now)?.forCluster()
        current = data
        if (data != null && !data.stale && !data.arrived && data.fixTime != null) {
            main.postDelayed(expire, (data.fixTime + 10001 - now).coerceAtLeast(1))
        }
        map.update(data, carContext.isDarkMode)
    }

    override fun onCarConfigurationChanged(newConfiguration: Configuration) = draw(current)

    override fun onDestroy(owner: LifecycleOwner) {
        AutoConnection.detachCluster(render)
        main.removeCallbacksAndMessages(null)
        carContext.getCarService(AppManager::class.java).setSurfaceCallback(null)
        map.close()
    }
}
