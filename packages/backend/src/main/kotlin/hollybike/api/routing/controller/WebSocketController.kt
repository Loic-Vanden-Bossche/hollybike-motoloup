/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.routing.controller

import hollybike.api.repository.User
import hollybike.api.services.UserEventPositionService
import hollybike.api.types.websocket.*
import hollybike.api.utils.websocket.AuthVerifier
import hollybike.api.utils.websocket.WebSocketRouter
import hollybike.api.utils.websocket.webSocket
import io.ktor.server.application.*
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.job
import java.util.concurrent.ConcurrentHashMap

class WebSocketController(
	application: Application,
	private val authVerifier: AuthVerifier,
	private val userEventPositionService: UserEventPositionService
) {
	init {
		application.apply {
			webSocket("/api/connect") {
				this.authVerifier = this@WebSocketController.authVerifier
				this.logger = application.log
				routing {
					userEventPosition()
				}
			}
		}
	}

	private fun WebSocketRouter.userEventPosition() {
		// The router belongs to one connection. Bind each stream to its own
		// authenticated participant, including when the client changes events.
		val subscriptions = ConcurrentHashMap<Int, Pair<User, Job>>()
		request("/event/{id}") {
			val eventId = parameters["id"]?.toIntOrNull() ?: return@request
			onSubscribe({ it.id.value in userEventPositionService.participants(eventId) }) { user ->
				val subscription = user to currentCoroutineContext().job
				subscriptions.put(eventId, subscription)?.second?.cancel()
				try {
					val members = userEventPositionService.participants(eventId)
					if (user.id.value !in members) return@onSubscribe
					userEventPositionService.currentPositions(eventId, members).forEach { point ->
						respond(UserReceivePosition(point))
					}
					userEventPositionService.getSendChannel(eventId).collect { position ->
						if (user.id.value in position.participants) {
							respond(position.message)
						} else {
							subscription.second.cancel()
						}
					}
				} finally {
					subscriptions.remove(eventId, subscription)
				}
			}
			onUnsubscribe {
				subscriptions.remove(eventId)?.second?.cancel()
			}
			val message = body ?: return@request
			if (message is UserSendPosition || message is StopUserSendPosition) {
				val user = subscriptions[eventId]?.first ?: return@request
				if (user.id.value in userEventPositionService.participants(eventId)) {
					userEventPositionService.getReceiveChannel(eventId, user.id.value).send(message)
				}
			}
		}
	}
}