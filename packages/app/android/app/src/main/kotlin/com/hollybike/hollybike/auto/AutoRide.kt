package com.hollybike.hollybike.auto

/** Projected data never enters an intent, a notification extra or persistent storage. */
internal data class AutoPoint(val lat: Double, val lon: Double) {
    companion object {
        fun read(lat: Number?, lon: Number?): AutoPoint? {
            val y = lat?.toDouble()?.takeIf { it in -85.0..85.0 } ?: return null
            val x = lon?.toDouble()?.takeIf { it in -180.0..180.0 } ?: return null
            return AutoPoint(y, x)
        }

        fun from(value: Any?): AutoPoint? {
            val row = value as? List<*> ?: return null
            return read(row.getOrNull(1) as? Number, row.getOrNull(0) as? Number)
        }
    }
}

internal fun Map<*, *>.line(key: String) = clean(this[key])

private fun clean(value: Any?) = (value as? String)
    ?.replace(Regex("""[\p{Cntrl}\p{Cf}]"""), " ")?.trim()?.take(100)?.takeIf { it.isNotEmpty() }

private fun Map<*, *>.measure(key: String, limit: Double) =
    (this[key] as? Number)?.toDouble()?.takeIf { it in 0.0..limit }

// A closed vocabulary prevents a profile name or a text payload from becoming
// a label in the map layer. Lower priority numbers get space first.
internal enum class AutoKind {
    HELP, TRAFFIC, WEATHER, PREVIEW, FUEL, STOP, MEET, PAUSE, LEAD, SWEEP, RIDER
}

internal data class AutoMarker(val point: AutoPoint, val kind: AutoKind) {
    companion object {
        private fun read(raw: Any?, rider: Boolean): AutoMarker? {
            val point = AutoPoint.from(raw) ?: return null
            val role = (raw as List<*>).getOrNull(2)
            val kind = if (rider) when (role) {
                "help" -> AutoKind.HELP
                "lead" -> AutoKind.LEAD
                "sweep" -> AutoKind.SWEEP
                "meet" -> AutoKind.MEET
                "pause" -> AutoKind.PAUSE
                else -> AutoKind.RIDER
            } else when (role) {
                "fuel" -> AutoKind.FUEL
                "stop" -> AutoKind.STOP
                "traffic" -> AutoKind.TRAFFIC
                "weather" -> AutoKind.WEATHER
                else -> return null
            }
            return AutoMarker(point, kind)
        }

        fun riders(value: Any?) = (value as? List<*>)?.take(16)?.mapNotNull { read(it, true) }.orEmpty()
        fun pins(value: Any?) = (value as? List<*>)?.take(8)?.mapNotNull { read(it, false) }.orEmpty()
    }
}

internal data class AutoLive(
    val hasCrew: Boolean = false,
    val connected: Boolean = false,
    val riders: Int = 0,
    val help: Int = 0,
    val lead: Boolean = false,
    val sweep: Boolean = false,
    val trafficAvailable: Boolean = false,
    val traffic: Int = 0,
    val weatherEnabled: Boolean = false,
    val weather: String? = null,
    val loading: Boolean = false,
    val range: Double? = null,
    val beforeReserve: Double? = null,
    val stop: String? = null,
    val fuelStop: String? = null,
    val alerts: List<String> = emptyList(),
    val pins: List<AutoMarker> = emptyList(),
) {
    fun expired() = AutoLive(hasCrew = hasCrew, weatherEnabled = weatherEnabled)

    companion object {
        fun read(value: Any?, fresh: Boolean, guiding: Boolean): AutoLive {
            val source = value as? Map<*, *> ?: return AutoLive()
            val active = fresh && source["connected"] == true
            val forecast = source["weatherEnabled"] == true
            val traffic = guiding && source["trafficAvailable"] == true
            fun count(key: String) = source.measure(key, 1e5)?.toInt() ?: 0
            return AutoLive(
                hasCrew = source["crew"] == true,
                connected = active,
                riders = if (active) count("riders") else 0,
                help = if (fresh) count("help") else 0,
                lead = active && source["lead"] == true,
                sweep = active && source["sweep"] == true,
                trafficAvailable = traffic,
                traffic = if (traffic) count("traffic") else 0,
                weatherEnabled = forecast,
                weather = source.line("weather").takeIf { guiding && forecast },
                loading = source["loading"] == true,
                range = source.measure("range", 1e7).takeIf { guiding },
                beforeReserve = source.measure("beforeReserve", 1e7).takeIf { guiding },
                stop = source.line("stop").takeIf { guiding },
                fuelStop = source.line("fuelStop").takeIf { guiding },
                alerts = if (!fresh) emptyList() else (source["alerts"] as? List<*>)
                    ?.take(5)?.mapNotNull { clean(it) }?.distinct().orEmpty(),
                pins = if (!guiding) emptyList() else AutoMarker.pins(source["pins"]).filter {
                    when (it.kind) {
                        AutoKind.WEATHER -> forecast
                        AutoKind.TRAFFIC -> traffic
                        else -> true
                    }
                },
            )
        }
    }
}

internal data class AutoRide(
    val id: String,
    val route: List<AutoPoint> = emptyList(),
    val position: AutoPoint? = null,
    val bearing: Double? = null,
    val progress: Double? = null,
    val stale: Boolean = true,
    val speed: Double? = null,
    val markers: List<AutoMarker> = emptyList(),
    val privateMode: Boolean = true,
    val online: Boolean = false,
    val guided: Boolean = true,
    val fixTime: Long? = null,
    val direction: String = "gps",
    val turn: String? = null,
    val road: String? = null,
    val meters: Double? = null,
    val nextDirection: String? = null,
    val nextTurn: String? = null,
    val nextMeters: Double? = null,
    val remaining: Double? = null,
    val seconds: Long? = null,
    val voice: Boolean = false,
    val status: String = "Recherche du GPS",
    val alert: String? = null,
    val urgent: Boolean = false,
    val simulation: Boolean = false,
    val offline: AutoOffline? = null,
    val live: AutoLive = AutoLive(),
    val preview: AutoPoint? = null,
) {
    val destination get() = route.lastOrNull()
    val arrived get() = progress == 1.0 && direction == "finish"
    val canGuide get() = !stale && !arrived && turn != null && meters != null

    fun stationPreview(point: AutoPoint?) =
        copy(preview = point.takeUnless { privateMode || stale || arrived })

    fun forCluster() = copy(markers = emptyList(), live = AutoLive(), alert = null, preview = null)

    fun at(now: Long): AutoRide {
        if (stale || arrived || (fixTime != null && now - fixTime in -2000L..10000L)) return this
        return copy(stale = true, speed = null, bearing = null, meters = null, position = null,
            markers = emptyList(), live = live.expired(), preview = null, remaining = null, seconds = null, turn = null, road = null,
            nextTurn = null, nextDirection = null, nextMeters = null, alert = null,
            status = "Signal GPS perdu", urgent = true)
    }

    /** The phone sends a full geometry only when a leg or the visibility changes. */
    fun update(frame: Map<*, *>, auto: Map<*, *>, now: Long): AutoRide {
        val private = auto["private"] != false
        val geometry = auto["route"] as? List<*>
        val points = when {
            private -> emptyList()
            geometry == null -> route
            geometry.size !in 2..5000 -> emptyList()
            else -> geometry.mapNotNull(AutoPoint::from).takeIf { it.size == geometry.size }.orEmpty()
        }
        val time = (auto["fixTime"] as? Number)?.toLong()
        val signal = frame.line("gps")
        val pending = frame["pending"] == true
        val fresh = signal in setOf("ok", "weak") && time != null && now - time in -2000L..10000L
        val direction = frame.line("direction") ?: "gps"
        val guiding = fresh && !pending && direction !in setOf("off", "wrong", "gps")
        val progress = auto.measure("progress", 1.0)
        val active = fresh && !(direction == "finish" && progress == 1.0)
        val info = if (private) null else auto["live"]
        val updated = AutoLive.read(info, active, active && guiding)
        val label = when {
            direction == "finish" && progress == 1.0 -> "Vous êtes arrivé"
            signal == "searching" -> "Recherche du GPS"
            !fresh -> "Signal GPS perdu"
            pending -> "Calcul de la liaison"
            direction == "wrong" -> "Sens opposé"
            direction == "off" -> "Hors du tracé"
            else -> frame.line("title") ?: "Guidage GPS"
        }
        return AutoRide(
            id, points, if (private || !fresh) null else AutoPoint.from(auto["position"]),
            if (private || !fresh) null else auto.measure("bearing", 360.0),
            progress, !fresh, if (fresh) auto.measure("speed", 100.0) else null,
            if (active && !private && (info == null || updated.connected))
                AutoMarker.riders(auto["markers"]) else emptyList(),
            private, !private && auto["online"] == true, fixTime = time, direction = direction,
            turn = auto.line("turn").takeIf { guiding },
            road = auto.line("road").takeIf { guiding && !private },
            meters = auto.measure("turnMeters", 1e7).takeIf { guiding },
            nextDirection = auto.line("nextDirection").takeIf { guiding },
            nextTurn = auto.line("nextTurn").takeIf { guiding },
            nextMeters = auto.measure("nextMeters", 1e7).takeIf { guiding },
            remaining = auto.measure("remainingMeters", 1e7).takeIf { guiding },
            seconds = auto.measure("remainingSeconds", 2592000.0)?.toLong().takeIf { guiding },
            voice = frame["voice"] == true,
            status = label,
            alert = frame.line("audioIssue") ?: frame.line("alert")?.takeUnless { private }
                ?: if (signal == "weak") "GPS imprécis" else null,
            urgent = frame["urgent"] == true, simulation = simulation, offline = offline,
            live = updated,
        )
    }
}
