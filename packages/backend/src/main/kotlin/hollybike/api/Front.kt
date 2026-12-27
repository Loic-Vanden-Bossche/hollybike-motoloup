/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api

import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.http.content.*
import io.ktor.server.request.*
import io.ktor.server.response.*
import io.ktor.server.routing.*

fun Application.frontend() {
	if (isOnPremise) {
		routing {
			get("/{...}") {
				if(call.request.uri.endsWith(".png")) {
					this::class.java.getResource("/front${call.request.uri}")?.readBytes()?.let {
						call.respondBytes(it, ContentType.Image.PNG)
					}
				}else if(call.request.uri.endsWith(".jpg")) {
					this::class.java.getResource("/front${call.request.uri}")?.readBytes()?.let {
						call.respondBytes(it, ContentType.Image.JPEG)
					}
				} else {
					this::class.java.getResource("/front/index.html")?.readText()?.let {
						call.respondText(it, ContentType.Text.Html)
					}
				}
			}
			// These paths must win over the catch-all even for HTML documents.
			staticResources("/ride-tools", "front/ride-tools")
			staticResources("/fonts", "front/fonts")
			// staticResources interprets dots in its base package as separators.
			get("/.well-known/assetlinks.json") {
				val links = this::class.java.getResource("/front/.well-known/assetlinks.json")
				if (links == null) call.respond(HttpStatusCode.NotFound)
				else call.respondBytes(links.readBytes(), ContentType.Application.Json)
			}
			staticResources("/assets", "front/assets")
			staticResources("/", "front")
		}
	}
}


