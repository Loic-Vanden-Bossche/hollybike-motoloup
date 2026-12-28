@file:Suppress("DEPRECATION")

package com.hollybike.hollybike.auto

import android.os.Handler
import android.os.Looper
import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.constraints.ConstraintManager
import androidx.car.app.model.Action
import androidx.car.app.model.ActionStrip
import androidx.car.app.model.ItemList
import androidx.car.app.model.ListTemplate
import androidx.car.app.model.MessageTemplate
import androidx.car.app.model.ParkedOnlyOnClickListener
import androidx.car.app.model.Row
import androidx.car.app.model.SearchTemplate
import androidx.car.app.model.Template
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import com.hollybike.hollybike.R
import com.hollybike.hollybike.tracking.TrackingForegroundService
import java.util.Locale

internal fun CarContext.rowLimit() = getCarService(ConstraintManager::class.java)
    .getContentLimit(ConstraintManager.CONTENT_LIMIT_TYPE_LIST).coerceIn(1, 6)

internal fun journalStatus(simulate: Boolean) =
    journalLabel(TrackingForegroundService.current?.recordingActive == true, simulate)

internal fun problem(code: String?): String = when (code) {
    "auth" -> "À l’arrêt, connectez-vous à HollyBike sur le téléphone."
    "stage" -> "Aucun tracé actif pour cette sortie. Vérifiez l’étape sur le téléphone à l’arrêt."
    "background" -> "À l’arrêt, activez le guidage écran éteint dans HollyBike."
    "too_far" -> "Choisissez une destination à moins de 150 km."
    "offline" -> "Serveur inaccessible. Essayez une sortie téléchargée."
    "timeout" -> "Le calcul a pris trop de temps. Réessayez."
    "gps" -> "Position indisponible. Vérifiez le GPS du téléphone à l’arrêt."
    "start" -> "Vérifiez les notifications et le GPS à l’arrêt ou lancez le guidage sur le téléphone."
    else -> "Itinéraire indisponible. Essayez un autre trajet."
}

internal class AutoLoops(ctx: CarContext, private val simulate: Boolean) : Screen(ctx) {
    override fun onGetTemplate(): Template {
        val items = ItemList.Builder()
        for (km in listOf(40, 80, 120)) {
            items.addItem(Row.Builder().setTitle("Environ $km km")
                .setImage(carContext.autoIcon(R.drawable.ic_auto_route))
                .setOnClickListener {
                    screenManager.push(AutoPlan(carContext, simulate, loopKm = km))
                }.build())
        }
        return ListTemplate.Builder().setHeaderAction(Action.BACK)
            .setTitle("Boucle au départ de votre position").setSingleList(items.build()).build()
    }
}

internal class AutoSearch(
    ctx: CarContext,
    private val simulate: Boolean,
    private val initial: AutoQuery? = null,
    private val resolve: (CarContext, AutoQuery, (AutoMatches) -> Unit) -> Unit = ::resolveAutoQuery,
) : Screen(ctx), SearchTemplate.SearchCallback {
    private var sequence = 0
    private var busy = false
    private var results = emptyList<AutoPlace>()
    private var lastQuery: AutoQuery? = null
    private var failure: AddressError? = null

    init { if (initial != null) search(initial) }

    override fun onSearchSubmitted(searchText: String) {
        val query = AutoQuery.search(searchText) ?: return carContext.message("Précisez la destination")
        search(query)
    }

    private fun search(query: AutoQuery) {
        val token = ++sequence
        lastQuery = query
        busy = true
        invalidate()
        resolve(carContext, query) { matches ->
            if (sequence == token && lifecycle.currentState != Lifecycle.State.DESTROYED) {
                results = matches.places
                failure = matches.error
                busy = false
                invalidate()
            }
        }
    }

    override fun onGetTemplate(): Template {
        val template = SearchTemplate.Builder(this).setHeaderAction(Action.BACK)
            .setShowKeyboardByDefault(initial == null).setSearchHint("Adresse ou lieu")
        if (initial != null) template.setInitialSearchText(initial.text)
        if (busy) return template.setLoading(true).build()
        val message = if (sequence == 0) "Recherchez un lieu avec Android" else "Aucun résultat. Précisez la ville."
        val items = ItemList.Builder().setNoItemsMessage(message)
        failure?.let { error ->
            items.addItem(Row.Builder().setTitle(error.label).addText("Réessayer")
                .setOnClickListener { lastQuery?.let(::search) }.build())
            if (carContext.rowLimit() > 1) {
                items.addItem(Row.Builder().setTitle("Sorties téléchargées")
                    .setOnClickListener { screenManager.push(AutoTracks(carContext, simulate)) }.build())
            }
        }
        for (place in results.take(carContext.rowLimit())) {
            items.addItem(Row.Builder().setTitle(place.label)
                .setOnClickListener { screenManager.push(AutoPlan(carContext, simulate, place)) }.build())
        }
        return template.setItemList(items.build()).build()
    }
}

internal class AutoTracks(ctx: CarContext, private val simulate: Boolean, private val club: Boolean = false) :
    Screen(ctx), DefaultLifecycleObserver {
    private val planner = AutoPlanner(ctx)
    private var loading = true
    private var message = if (club) "Aucune inscription à une sortie en cours." else "À l’arrêt, téléchargez une sortie avec tracé sur le téléphone."
    private var tracks = emptyList<Map<*, *>>()
    private var page = 0
    private var account = ""

    init { lifecycle.addObserver(this) }

    override fun onCreate(owner: LifecycleOwner) {
        planner.call("check") { id, error ->
            if (id !is String) {
                message = problem(error ?: "auth")
                loading = false
                invalidate()
                return@call
            }
            account = id
            planner.call(if (club) "clubs" else "list", mapOf("account" to id)) { list, code ->
                if (code != null) message = problem(code)
                tracks = (list as? List<*>)?.filterIsInstance<Map<*, *>>().orEmpty()
                loading = false
                planner.close()
                invalidate()
            }
        }
    }

    override fun onDestroy(owner: LifecycleOwner) = planner.close()

    override fun onGetTemplate(): Template {
        val template = ListTemplate.Builder().setTitle(if (club) "Sorties en cours" else "Sorties téléchargées").setHeaderAction(Action.BACK)
        if (loading) return template.setLoading(true).build()
        val items = ItemList.Builder().setNoItemsMessage(message)
        val limit = carContext.rowLimit()
        val range = trackPage(tracks.size, limit, page)
        if (tracks.isNotEmpty()) {
            val label = if (club) "Sorties" else "Tracés"
            template.setTitle("$label · ${range.first + 1}–${range.last + 1} sur ${tracks.size}")
        }
        if (tracks.size > limit) {
            val last = range.last == tracks.lastIndex
            val next = Action.Builder().setTitle(if (last) "Début" else "Suite")
                .setOnClickListener(ParkedOnlyOnClickListener.create {
                    page = if (last) 0 else page + 1
                    invalidate()
                }).build()
            template.setActionStrip(ActionStrip.Builder().addAction(next).build())
        }
        for (index in range) {
            val track = tracks[index]
            val key = track.line("key") ?: continue
            val title = track.line("title") ?: continue
            items.addItem(Row.Builder().setTitle(title).addText(track.line("detail") ?: "Hors ligne")
                .setOnClickListener {
                    screenManager.push(AutoPlan(carContext, simulate, track = key, name = title, owner = account, club = club))
                }.build())
        }
        return template.setSingleList(items.build()).build()
    }
}

/** Explicit choice before any online routing. A second confirmation shows the
 * actual distance, since generated loops can differ from the requested length. */
internal class AutoPlan(
    ctx: CarContext,
    private val simulate: Boolean,
    private val destination: AutoPlace? = null,
    private val loopKm: Int? = null,
    private val track: String? = null,
    private val club: Boolean = false,
    name: String? = null,
    private val owner: String? = null,
) : Screen(ctx), DefaultLifecycleObserver {
    private val title = name ?: destination?.label ?: "Boucle de $loopKm km"
    private val planner = AutoPlanner(ctx)
    private val gps = AutoGps(ctx)
    private val main = Handler(Looper.getMainLooper())
    private var loading: String? = null
    private var error: String? = null
    private var variant = 0
    private var transfer: Map<*, *>? = null
    private var destroyed = false

    init { lifecycle.addObserver(this) }

    override fun onDestroy(owner: LifecycleOwner) {
        destroyed = true
        main.removeCallbacksAndMessages(null)
        gps.close()
        planner.close()
        AutoConnection.cancel(this)
    }

    private fun fail(code: String?) {
        if (destroyed) return
        loading = null
        error = problem(code)
        transfer = null
        invalidate()
    }

    private fun calculate(profile: String = "fast") {
        if (loading != null) return
        carContext.withGps(true) {
            if (destroyed || loading != null || screenManager.top !== this) return@withGps
            error = null
            transfer = null
            loading = "Préparation du trajet"
            invalidate()
            planner.call("check") { account, code ->
                if (account !is String || owner != null && account != owner) {
                    fail(code ?: "auth")
                    return@call
                }
                val args = mutableMapOf<String, Any>("account" to account)
                if (track != null) {
                    args[if (club) "club" else "key"] = track
                    plan(args)
                    return@call
                }
                if (destination != null) {
                    args["lat"] = destination.point.lat
                    args["lon"] = destination.point.lon
                    args["label"] = destination.label
                    args["profile"] = profile
                    args["avoidHighways"] = profile == "winding"
                    args["avoidTolls"] = profile == "winding"
                } else {
                    args["loopKm"] = checkNotNull(loopKm)
                    args["variant"] = variant
                }
                loading = "Recherche du GPS"
                invalidate()
                main.postDelayed({ gps.close(); fail("gps") }, 20000)
                if (!gps.start { location ->
                    val point = location.reliable() ?: return@start
                    main.removeCallbacksAndMessages(null)
                    gps.close()
                    args["fromLat"] = point.lat
                    args["fromLon"] = point.lon
                    plan(args)
                }) {
                    main.removeCallbacksAndMessages(null)
                    fail("gps")
                }
            }
        }
    }

    private fun plan(args: Map<String, Any>) {
        loading = if (track == null) "Calcul de l’itinéraire" else "Lecture du tracé"
        invalidate()
        planner.call("plan", args) { data, code ->
            if (data !is Map<*, *> || data["account"] != args["account"] || data["meters"] !is Number) {
                return@call fail(code)
            }
            loading = null
            transfer = data
            invalidate()
        }
    }

    private fun launch(data: Map<*, *>) {
        if (loading != null || transfer !== data) return
        loading = "Démarrage du guidage"
        invalidate()
        planner.call("check") { account, code ->
            if (account !is String || account != data["account"]) return@call fail(code ?: "auth")
            planner.close()
            AutoConnection.launch(carContext, this, data, simulate) { ok ->
                if (!ok) fail("start")
            }
        }
    }

    override fun onGetTemplate(): Template {
        val data = transfer
        val body = loading ?: if (data != null) {
            val km = (data["meters"] as Number).toDouble() / 1000
            val minutes = (data["seconds"] as? Number)?.toLong()?.let { (it + 59) / 60 }
            listOfNotNull(String.format(Locale.FRANCE, "%.1f km", km),
                minutes?.let { if (it >= 60) "${it / 60} h ${it % 60} min" else "$it min" },
                if (club && !simulate) "Groupe en direct" else if (club) "Simulation" else if (track != null) "Hors ligne" else null).joinToString(" · ")
        } else error ?: when {
            club -> "Suivre l’étape en cours. Votre position ne sera pas partagée automatiquement."
            track != null -> "Suivre cette étape hors ligne depuis son départ."
            destination != null -> "Calcul en ligne depuis votre position. Sinueux évite autoroutes et péages."
            else -> "Calcul en ligne depuis votre position, avec retour au départ."
        }
        val status = journalStatus(simulate)
        val message = if (simulate || loading != null || error != null) body else
            "$status · $body" + if (data != null && status == "Guidage seul") "\nSans enregistrement. Lancez une balade sur le téléphone pour garder la trace." else ""
        val builder = MessageTemplate.Builder(message).setHeaderAction(Action.BACK)
            .setTitle(if (simulate) "Simulation · $title" else title)
        if (loading != null) return builder.setLoading(true).build()
        fun button(label: String, click: () -> Unit) {
            builder.addAction(Action.Builder().setTitle(label).setOnClickListener { click() }.build())
        }
        if (data != null) {
            button(if (simulate) "Simuler" else "Démarrer le guidage") { launch(data) }
            if (loopKm != null) button("Autre boucle") { variant = (variant + 1) % 4; calculate() }
        } else if (destination != null) {
            button("Sinueux") { calculate("winding") }
            button("Rapide") { calculate() }
        } else button(if (track != null) "Préparer" else "Calculer") { calculate() }
        return builder.build()
    }
}
