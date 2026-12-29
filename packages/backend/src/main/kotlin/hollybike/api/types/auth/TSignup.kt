/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.types.auth

import hollybike.api.types.user.EUserScope
import kotlinx.serialization.Serializable

@Serializable
data class TSignup(
	val email: String,
	val password: String,
	val username: String,
	val verify: String,
	val association: Int,
	val role: EUserScope,
	val invitation: Int
)

@Serializable
data class TInvitationProof(
	val verify: String,
	val association: Int,
	val role: EUserScope,
	val invitation: Int
)

@Serializable
data class TInvitationPreview(
	val name: String,
	val role: EUserScope,
	val logo: String? = null,
	val brand: TInvitationBrand? = null
)

// Only the visual data needed before sign-up. Club contact details remain private.
@Serializable
data class TInvitationBrand(
	val tagline: String,
	val day: Map<String, String>,
	val night: Map<String, String>,
	val images: Map<String, String>,
	val effect: String? = null,
	val effectIntensity: Int? = null
)
