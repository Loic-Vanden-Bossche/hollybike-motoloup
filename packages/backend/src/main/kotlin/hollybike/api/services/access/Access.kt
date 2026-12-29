package hollybike.api.services.access

import kotlinx.serialization.Serializable

@Serializable
internal data class AccessChange(
    val action: String, val rules: String? = null, val request: Int? = null,
    val club: Int? = null, val step: Int? = null, val referent: String? = null,
    val places: Int? = null, val quota: Int? = null,
)

@Serializable
internal data class DiscoveryChange(
    val action: String, val link: String? = null, val name: String? = null, val email: String? = null,
    val pass: String? = null, val feedback: String? = null, val contact: Boolean = false,
)

@Serializable
internal data class PassSignup(val pass: String, val username: String, val password: String)

@Serializable
internal data class PassLink(val pass: String)

@Serializable
internal data class Choice(val id: Int, val name: String)

@Serializable
internal data class DiscoveryRequest(
    val id: Int, val name: String, val email: String, val state: String, val attended: Boolean,
    val feedback: String?, val contact: Boolean, val membership: String,
)

@Serializable
internal data class Metrics(val opened: Int, val first: Int, val second: Int)

@Serializable
internal data class AccessBoard(
    val link: String?, val rules: String, val remaining: Int?, val admin: Boolean,
    val requests: List<DiscoveryRequest>, val steps: List<Choice>, val clubs: List<Choice>,
    val quotas: List<Quota>, val metrics: Metrics,
)

@Serializable
internal data class DiscoveryDate(val link: String, val name: String, val start: Long, val activity: String)

@Serializable
internal data class Guest(
    val club: String, val event: Int, val name: String, val activity: String, val start: Long, val end: Long,
    val rules: String, val state: String, val pass: String?, val program: String?, val membership: String,
    val feedback: String?, val contact: Boolean, val attended: Boolean, val others: List<DiscoveryDate>,
)

@Serializable
internal data class Quota(
    val id: Int, val club: Int, val name: String, val step: Int?, val route: String,
    val referent: String, val places: Int, val confirmed: Int, val joined: Boolean,
)

@Serializable
internal data class Meeting(
    val club: String, val event: Int, val name: String, val activity: String, val start: Long, val end: Long,
    val program: String, val quotas: List<Quota>,
)
