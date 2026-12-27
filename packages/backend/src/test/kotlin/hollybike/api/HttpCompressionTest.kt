package hollybike.api

import hollybike.api.plugins.configureHTTP
import io.kotest.core.spec.style.FunSpec
import io.ktor.client.request.*
import io.ktor.client.statement.*
import io.ktor.http.*
import io.ktor.server.response.*
import io.ktor.server.routing.*
import io.ktor.server.testing.*
import java.util.zip.GZIPInputStream
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertNull

class HttpCompressionTest : FunSpec({
	test("embedded HTML works with strict HTTP decoders") {
		val html = "<html>" + "<p>Itinéraire</p>".repeat(100) + "</html>"
		testApplication {
			application {
				configureHTTP()
				routing {
					get("/tool.html") { call.respondText(html, ContentType.Text.Html) }
				}
			}
			val compressed = client.get("/tool.html") {
				header(HttpHeaders.AcceptEncoding, "gzip,deflate,br")
			}
			assertEquals("gzip", compressed.headers[HttpHeaders.ContentEncoding])
			val decoded = GZIPInputStream(compressed.bodyAsBytes().inputStream()).use { it.readBytes() }
			assertContentEquals(html.toByteArray(), decoded)

			val plain = client.get("/tool.html") {
				header(HttpHeaders.AcceptEncoding, "deflate")
			}
			assertNull(plain.headers[HttpHeaders.ContentEncoding])
			assertContentEquals(html.toByteArray(), plain.bodyAsBytes())
		}
	}
})
