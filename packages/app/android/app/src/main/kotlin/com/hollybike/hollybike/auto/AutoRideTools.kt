@file:Suppress("DEPRECATION")

package com.hollybike.hollybike.auto

import android.os.Handler
import android.os.Looper
import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.ScreenManager
import androidx.car.app.model.Action
import androidx.car.app.model.ItemList
import androidx.car.app.model.ListTemplate
import androidx.car.app.model.MessageTemplate
import androidx.car.app.model.Row
import androidx.car.app.model.Template
import androidx.car.app.navigation.model.MapWithContentTemplate
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import com.hollybike.hollybike.R
import com.hollybike.hollybike.tracking.TrackingForegroundService

/** Each menu belongs to one ride. Keep the guidance surface on hosts that
 * support it and give it priority again on approach to a turn or a hazard. */
internal class AutoRideTools(
    private val ctx: CarContext,
    private val map: AutoMap,
    private val navigate: (AutoPlace, String) -> Unit,
) {
    private val screens get() = ctx.getCarService(ScreenManager::class.java)
    private val timer = Handler(Looper.getMainLooper())
    private var ride: AutoRide? = null
    private var fuel: Map<*, *> = emptyMap<Any, Any>()
    private var coordination: Map<*, *>? = null
    private var viewingDay = false
    private var viewingRescue = false
    private var rescue: Map<*, *>? = null
    private val rescueTimeout = Runnable {
        if (viewingRescue && rescue == null) {
            rescue = mapOf("message" to "Téléphone indisponible. Relancez le calcul.")
            (screens.top as? Menu)?.refresh()
        }
    }
    private var planner: AutoPlanner? = null
    private var freeOwner: String? = null
    private var browsingFuel = false
    var preview: AutoPoint? = null
        private set
    private val timeout = Runnable { if (screens.top is Menu) screens.popToRoot() }

    private fun command(action: String) {
        ride?.takeIf { it.guided }?.let { TrackingForegroundService.current?.action(it.id, action) }
    }

    private val AutoRide.stopped get() = !stale && (speed ?: 99.0) in 0.0..1.0
    private val AutoRide.imminent get() = !stopped && canGuide && meters!! <= maxOf(90.0, (speed ?: 0.0) * 8)

    private fun arm() {
        timer.removeCallbacks(timeout)
        if (ride?.stopped == false && screens.top is Menu) timer.postDelayed(timeout, 10000)
    }

    fun close() {
        timer.removeCallbacksAndMessages(null)
        planner?.close()
        planner = null
        freeOwner = null
        preview = null
        browsingFuel = false
        fuel = emptyMap<Any, Any>()
        coordination = null
        viewingDay = false
        viewingRescue = false
        rescue = null
        ride = null
    }

    fun update(next: AutoRide?) {
        val old = ride
        if (old?.id != next?.id) close()
        ride = next
        if (next?.privateMode == true) {
            coordination = null
            fuel = emptyMap<Any, Any>()
        }
        if (next == null || screens.stackSize <= 1 || screens.top !is Menu) return
        if (next.stale || next.arrived || next.privateMode || ((viewingDay || viewingRescue) && !next.stopped) ||
            next.urgent && next.alert != old?.alert ||
            next.imminent) {
            screens.popToRoot()
            return
        }
        val changed = old?.stopped != next.stopped
        if (changed) arm()
        if (changed || !browsingFuel && old?.live != next.live) (screens.top as? Menu)?.refresh()
    }

    fun feedback(id: String, data: Map<*, *>) {
        if (ride?.id != id || ride?.privateMode != false) return
        (data["rescue"] as? Map<*, *>)?.let { state ->
            if (!viewingRescue || ride?.stopped != true) return
            timer.removeCallbacks(rescueTimeout)
            rescue = state
            state.line("message")?.let { ctx.message(it) }
            if (state["launched"] == true) screens.popToRoot()
            else (screens.top as? Menu)?.refresh()
            return
        }
        (data["coordination"] as? Map<*, *>)?.let { state ->
            if (!viewingDay || ride?.stopped != true) return
            coordination = state
            state.line("message")?.let { ctx.message(it) }
            if (state["launched"] == true) screens.popToRoot()
            else (screens.top as? Menu)?.refresh()
            return
        }
        data.line("groupFeedback")?.let { ctx.message(it) }
        val state = data["fuel"] as? Map<*, *> ?: return
        fuel = state
        if (state["status"] in setOf("added", "cancelled")) {
            if (browsingFuel && screens.top is Menu) screens.popToRoot() else command("autoFuelClear")
            ctx.message(state.line("message") ?: if (state["status"] == "added") "Station ajoutée" else "Pause annulée")
        } else (screens.top as? Menu)?.refresh()
    }

    private inner class Menu(
        private val id: String,
        val cleanup: () -> Unit,
        val build: (AutoRide) -> Template,
    ) : Screen(ctx), DefaultLifecycleObserver {
        init { lifecycle.addObserver(this) }
        override fun onStart(owner: LifecycleOwner) {
            arm()
            invalidate()
        }
        override fun onDestroy(owner: LifecycleOwner) = cleanup()
        override fun onGetTemplate(): Template {
            val current = ride?.takeIf { it.id == id } ?: return MessageTemplate.Builder("Trajet terminé").build()
            val content = build(current)
            return if (!current.privateMode && runCatching { ctx.carAppApiLevel }.getOrDefault(4) >= 7) {
                MapWithContentTemplate.Builder().setContentTemplate(content).build()
            } else content
        }
        fun refresh() = invalidate()
    }

    private fun menu(cleanup: () -> Unit = {}, build: (AutoRide) -> Template) {
        val current = ride ?: return
        if (current.imminent) {
            ctx.message("Après la manœuvre")
            return
        }
        screens.push(Menu(current.id, cleanup, build))
    }

    private inner class Options(private val title: String) {
        private val items = ItemList.Builder()
        private val limit = ctx.rowLimit()
        private var size = 0

        fun row(label: String, detail: String? = null, icon: Int? = null, click: (() -> Unit)? = null) {
            if (++size > limit) return
            val row = Row.Builder().setTitle(label)
            detail?.let { row.addText(it) }
            icon?.let { row.setImage(ctx.autoIcon(it)) }
            val owner = screens.top
            if (click != null) row.setOnClickListener {
                if (screens.top === owner) click()
            }
            items.addItem(row.build())
        }
        fun template() = ListTemplate.Builder().setTitle(title).setHeaderAction(Action.BACK)
            .setSingleList(items.build()).build()
    }

    private fun confirm(title: String, body: String, action: String? = null, click: () -> Unit = {}): MessageTemplate {
        val builder = MessageTemplate.Builder(body).setTitle(title).setHeaderAction(Action.BACK)
        val owner = screens.top
        if (action != null) builder.addAction(Action.Builder().setTitle(action).setOnClickListener {
            if (screens.top === owner) click()
        }.build())
        return builder.build()
    }

    fun trip() = menu { data ->
        val live = data.live
        Options("Trajet · ${journalStatus(data.simulation)}").apply {
            if (!data.privateMode && live.hasCrew) {
                val people = listOfNotNull(
                    if (live.connected) "${live.riders} en direct" else "Direct indisponible",
                    if (live.help > 0) "${live.help} en difficulté" else null,
                    if (live.lead) "Ouvreur" else null, if (live.sweep) "Serre-file" else null,
                )
                row("Groupe", people.joinToString(" · "), R.drawable.ic_auto_group, ::group)
            }
            if (!data.privateMode && !data.simulation) {
                row("Alertes et météo", live.alerts.firstOrNull() ?: live.weather ?: traffic(live),
                    R.drawable.ic_auto_alert, ::alerts)
            }
            if (data.stopped && data.guided && !data.privateMode && !data.simulation) {
                row("Hors connexion", "Retour au tracé ou pause essence", R.drawable.ic_auto_route, ::offline)
            }
            if (data.canGuide) row("Répéter", data.turn, R.drawable.ic_auto_repeat) {
                screens.popToRoot()
                command("repeat")
            }
            if (data.route.isNotEmpty()) row("Vue d’ensemble", live.stop, R.drawable.ic_auto_route) {
                screens.popToRoot()
                map.overview()
            }
            if (data.privateMode && !data.canGuide) row("Carte masquée", data.status)
        }.template()
    }

    private fun traffic(live: AutoLive) = when {
        live.loading -> "Actualisation en cours"
        !live.trafficAvailable -> "Trafic indisponible"
        live.traffic == 0 -> "Aucun incident signalé"
        else -> "Incidents sur le trajet · ${live.traffic}"
    }

    private fun alerts() = menu { data ->
        val live = data.live
        Options("Conditions de route").apply {
            val online = TrackingForegroundService.current?.onlineGuide(data.id) == true
            row("Météo", live.weather ?: when {
                !online -> "Indisponible hors connexion"
                live.weatherEnabled -> "Activée · Prévisions indisponibles"
                else -> "Activer sur le trajet"
            }, R.drawable.ic_auto_weather, if (!online) null else ({
                menu { current ->
                    val enabled = current.live.weatherEnabled
                    confirm("Météo du trajet",
                        if (enabled) "Suspendre les prévisions pour ce guidage ?"
                        else "Envoyer des points du tracé à Open-Meteo pour les prévisions ?",
                        if (enabled) "Désactiver" else "Activer") {
                        if (ride?.live?.weatherEnabled == enabled) command("autoWeather")
                        screens.popToRoot()
                    }
                }
            }))
            row("Trafic", traffic(live), R.drawable.ic_auto_alert)
            live.alerts.forEach { row(it) }
        }.template()
    }

    private fun group() = menu { data ->
        val live = data.live
        val sharing = TrackingForegroundService.current?.sharingWithGroup(data.id) == true
        val status = if (sharing) "Mon partage activé" else "Mon partage désactivé"
        if (!data.stopped || !live.hasCrew) {
            confirm("Groupe · ${live.riders} en direct",
                "$status · ${live.alerts.firstOrNull() ?: "Signaux disponibles à l’arrêt"}")
        } else Options("Groupe · $status").apply {
            fun Options.signal(label: String, key: String, icon: Int? = null) {
                row(label, icon = icon) {
                    menu {
                        confirm(label, "Transmettre au groupe de la sortie ?", "Confirmer") {
                            command("autoSignal:$key")
                            screens.popToRoot()
                        }
                    }
                }
            }
            signal("Besoin d’essence", "fuel", R.drawable.ic_auto_fuel)
            signal("Problème mécanique", "mechanical", R.drawable.ic_auto_alert)
            row("Regroupement et plan B", "Parcours et changements", R.drawable.ic_auto_route, ::regroup)
            row("Autres signaux", "Pause, arrivée ou retrait du signal") {
                menu { state ->
                    if (!state.stopped) confirm("Groupe", "Signaux disponibles à l’arrêt")
                    else Options("Autres signaux").apply {
                        signal("Effacer mon signal", "clear")
                        signal("Je fais une pause", "pause")
                        signal("Tout va bien", "ok")
                        signal("Je vous rejoins au prochain arrêt", "meet")
                    }.template()
                }
            }
        }.template()
    }

    private fun regroup() {
        if (ride?.stopped != true || ride?.privateMode == true) return
        viewingDay = true
        coordination = null
        menu(cleanup = {
            viewingDay = false
            coordination = null
            command("autoDayStop")
        }) { current ->
            val day = coordination
            val version = (day?.get("version") as? Number)?.toInt()
            val updated = (day?.get("updated") as? Number)?.toLong()
            val summary = day?.line("briefing")
            val reading = day?.get("reading") == true
            fun request(value: String) {
                if (ride?.stopped == true && ride?.privateMode == false && viewingDay) {
                    command(value)
                }
            }
            Options("Regroupement").apply {
                if (!current.stopped) row("Disponible à l’arrêt")
                else {
                    if (day == null) row("Vérification en cours…")
                    else if (version != null) {
                        val confirmed = day["confirmed"] == true
                        val difference = day.line("difference")
                        val copy = when (day["downloaded"]) {
                            true -> "Copie téléchargée"
                            false -> "Sans copie locale"
                            else -> "Copie non vérifiée"
                        }
                        row("Plan B · $copy", difference)
                        if (confirmed) row("Guider sur le plan B", "Version $version confirmée") {
                            request("autoDayGuide:$version")
                        } else row("Confirmer la version $version", difference) {
                            request("autoDayConfirm:$version")
                        }
                    } else row(day.line("message") ?: "Aucun plan B publié")
                    if (!summary.isNullOrBlank() && updated != null) {
                        val time = java.text.SimpleDateFormat("HH:mm", java.util.Locale.FRANCE)
                            .format(java.util.Date(updated))
                        row(if (reading) "Arrêter la lecture" else "Écouter les changements", "$time · $summary") {
                            if (reading) {
                                request("autoDayStop")
                                request("autoDay")
                            } else request("autoDayListen:$updated")
                        }
                    }
                    row("Actualiser") { request("autoDay") }
                }
            }.template()
        }
        command("autoDay")
    }

    private fun offline() = menu { data ->
        Options("Hors connexion").apply {
            if (data.stopped) {
                row("Comparer les retours") { localOptions(false) }
                row("Pause essence", "Stations enregistrées") { localOptions(true) }
            } else row("Disponible à l’arrêt")
        }.template()
    }

    private fun localOptions(stops: Boolean) {
        if (ride?.stopped != true || ride?.privateMode != false) return
        val query = if (stops) "autoLocalStops" else "autoLocalReturns"
        fun request(action: String) {
            if (ride?.stopped != true || !viewingRescue) return
            rescue = null
            timer.removeCallbacks(rescueTimeout)
            timer.postDelayed(rescueTimeout, 20000)
            (screens.top as? Menu)?.refresh()
            command(action)
        }
        viewingRescue = true
        rescue = null
        menu(cleanup = {
            timer.removeCallbacks(rescueTimeout)
            viewingRescue = false
            rescue = null
            command("autoLocalClose")
        }) { current ->
            val state = rescue
            Options(if (stops) "Pauses enregistrées" else "Retours hors connexion").apply {
                when {
                    !current.stopped -> row("Disponible à l’arrêt")
                    state == null -> row("Calcul sur le téléphone…")
                    state["active"] == true -> row("Reprendre le tracé initial") { request("autoLocalCancel") }
                    else -> {
                        state.line("message")?.let { row(it) }
                        (state["choices"] as? List<*>)?.filterIsInstance<Map<*, *>>()?.forEach { item ->
                            val name = item.line("title") ?: return@forEach
                            val detail = item.line("detail") ?: return@forEach
                            val key = item.line("key")
                            if (key == null) row(name, detail) else row(name, detail) {
                                menu { next ->
                                    if (next.stopped) confirm(name, detail, if (stops) "Ajouter la pause" else "Guider") {
                                        if (ride?.stopped == true && viewingRescue) {
                                            screens.pop()
                                            request("autoLocalGo:$key")
                                        }
                                    } else confirm("Hors connexion", "Disponible à l’arrêt")
                                }
                            }
                        }
                        row("Actualiser") { request(query) }
                    }
                }
            }.template()
        }
        request(query)
    }

    fun fuel() {
        val data = ride ?: return
        if (data.stale || data.position == null) return ctx.message("En attente du GPS")
        if (data.privateMode || data.simulation || data.arrived) return
        // Push before starting a request. A rejected or obsolete tap must never send a location.
        val before = screens.top
        menu(cleanup = {
            browsingFuel = false
            planner?.close()
            planner = null
            freeOwner = null
            if (fuel["status"] != "adding") command("autoFuelClear")
        }) { current -> stations(current) }
        if (before === screens.top) return
        browsingFuel = true
        if (fuel["active"] == true || fuel["status"] == "adding") return
        if (data.guided && fuel["available"] == false) return
        fuel = mapOf("status" to "loading")
        if (data.guided) command("autoFuel") else nearby(data.position)
    }

    private fun nearby(here: AutoPoint) {
        val worker = AutoPlanner(ctx)
        planner = worker
        fun result(raw: Any?, error: String?) {
            if (planner !== worker) return
            worker.close()
            fuel = raw as? Map<*, *> ?: mapOf("status" to "error", "message" to problem(error))
            (screens.top as? Menu)?.refresh()
        }
        worker.call("check") { account, code ->
            if (account !is String) result(null, code ?: "auth")
            else {
                freeOwner = account
                worker.call("fuel", mapOf("account" to account, "fromLat" to here.lat, "fromLon" to here.lon),
                    ::result)
            }
        }
    }

    private fun stations(data: AutoRide): Template {
        val range = data.live.beforeReserve?.let { "${(it / 1000).toInt()} km avant réserve" }
            ?: data.live.range?.let { "Autonomie ${(it / 1000).toInt()} km" }
        val title = listOfNotNull("Essence", fuel.line("type"), range).joinToString(" · ")
        if (fuel["active"] == true) {
            val cancel = fuel["canCancel"] == true
            return confirm(title, data.live.fuelStop ?: "Station déjà prévue",
                if (cancel) "Retirer la pause" else null) {
                menu { confirm("Retirer la pause ?", "Rétablir le trajet initial.", "Confirmer") {
                    screens.pop()
                    command("autoFuelCancel")
                } }
            }
        }
        if (fuel["status"] == "loading" || fuel["status"] == "adding") {
            return ListTemplate.Builder().setTitle(title).setHeaderAction(Action.BACK).setLoading(true).build()
        }
        val entries = (fuel["stations"] as? List<*>)?.filterIsInstance<Map<*, *>>().orEmpty()
        if (entries.isEmpty()) return confirm(title, fuel.line("message") ?: "Stations indisponibles")
        return Options(title).apply {
            for (entry in entries) {
                val name = entry.line("title") ?: continue
                val point = AutoPoint.from(entry["point"]) ?: continue
                val key = entry.line("key") ?: continue
                val detail = entry.line("detail")
                row(name, detail, R.drawable.ic_auto_fuel) { station(name, detail, point, key) }
            }
        }.template()
    }

    private fun station(name: String, detail: String?, point: AutoPoint, key: String) {
        val before = screens.top
        menu(cleanup = {
            preview = null
            map.update(ride, ctx.isDarkMode)
            map.recenter()
        }) { current ->
            val canAdd = if (current.guided) fuel["canAdd"] == true else current.stopped
            val subtitle = when {
                current.guided && TrackingForegroundService.current?.onlineGuide(current.id) == false ->
                    "Station téléchargée · Consultation seule"
                !canAdd -> "Modification indisponible en roulant ou sans GPS précis"
                current.guided -> "Détour avec retour au tracé"
                else -> "Nouvelle destination"
            }
            confirm(name, listOfNotNull(detail, subtitle).joinToString(" · "),
                if (canAdd) if (current.guided) "Ajouter la pause" else "Préparer" else null) {
                val now = ride ?: return@confirm
                if (now.stale || now.privateMode) return@confirm
                if (now.guided) {
                    screens.pop()
                    command("autoFuel:$key")
                } else if (now.stopped) {
                    val owner = freeOwner ?: return@confirm
                    screens.popToRoot()
                    navigate(AutoPlace(name, point), owner)
                }
            }
        }
        if (before !== screens.top) {
            preview = point
            map.update(ride?.stationPreview(point), ctx.isDarkMode)
            map.overview()
        }
    }
}
