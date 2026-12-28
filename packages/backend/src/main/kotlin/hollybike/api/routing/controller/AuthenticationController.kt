/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.routing.controller

import hollybike.api.conf
import hollybike.api.exceptions.*
import hollybike.api.routing.resources.Auth
import hollybike.api.services.auth.AuthService
import hollybike.api.types.auth.TInvitationProof
import hollybike.api.types.auth.TLogin
import hollybike.api.types.auth.TRefresh
import hollybike.api.types.auth.TSignup
import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.request.*
import io.ktor.server.resources.*
import io.ktor.server.response.*
import io.ktor.server.routing.Route
import io.ktor.server.routing.routing

class AuthenticationController(
	application: Application,
	private val authService: AuthService
) {
	init {
		application.routing {
			login()
			invitationPreview()
			signup()
			refreshToken()
		}
	}

	private fun Route.login() {
		post<Auth.Login> {
			val login = call.receive<TLogin>()
			authService.login(login).onSuccess {
				call.respond(it)
			}.onFailure {
				when (it) {
					is UserNotFoundException -> call.respond(HttpStatusCode.NotFound, "Utilisateur inconnu")
					is UserWrongPassword -> call.respond(HttpStatusCode.Unauthorized, "Mauvais mot de passe")
					is UserDisabled -> call.respond(HttpStatusCode.Forbidden)
				}
			}
		}
	}

	private fun Route.invitationPreview() {
		post<Auth.InvitationPreview> {
			call.response.header(HttpHeaders.CacheControl, "no-store")
			val proof = call.receive<TInvitationProof>()
			val host = call.application.attributes.conf.security.domain
			val preview = authService.invitationPreview(host, proof)
			if (preview == null) call.respond(HttpStatusCode.Gone)
			else call.respond(preview)
		}
	}

	private fun Route.signup() {
		post<Auth.Signup> {
			val signup = call.receive<TSignup>()
			val host = call.application.attributes.conf.security.domain
			authService.signup(host, signup).onSuccess {
				call.respond(it)
			}.onFailure {
				when (it) {
					is PasswordInvalid -> call.respond(HttpStatusCode.BadRequest, it.message ?: "Mot de passe invalide")
					is InvalidMailException -> call.respond(HttpStatusCode.BadRequest, "Email invalide")
					is NotAllowedException -> call.respond(HttpStatusCode.Unauthorized, "Lien invalide")
					is InvitationNotFoundException -> call.respond(HttpStatusCode.NotFound, "Aucune invitation valide")
					is UserAlreadyExists -> call.respond(HttpStatusCode.Conflict, "L'utilisateur existe déjà")
					else -> {
						it.printStackTrace()
						call.respond(HttpStatusCode.InternalServerError)
					}
				}
			}
		}
	}

	private fun Route.refreshToken() {
		patch<Auth.Refresh> {
			val refresh = call.receive<TRefresh>()
			call.response.header(HttpHeaders.CacheControl, "no-store")
			if (refresh.requestId != null && !refresh.requestId.matches(Regex("[A-Za-z0-9_-]{43}"))) {
				call.respond(HttpStatusCode.BadRequest)
				return@patch
			}
			authService.refreshAccessToken(refresh)?.let {
				call.respond(it)
			} ?: run {
				call.respond(HttpStatusCode.Forbidden, "invalid_session")
			}
		}
	}
}



