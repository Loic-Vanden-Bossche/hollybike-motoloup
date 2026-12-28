/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api

import hollybike.api.base.IntegrationSpec
import hollybike.api.base.value
import hollybike.api.stores.UserStore
import hollybike.api.types.auth.TAuthInfo
import hollybike.api.types.auth.TInvitationProof
import hollybike.api.types.auth.TInvitationPreview
import hollybike.api.types.auth.TLogin
import hollybike.api.types.auth.TRefresh
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import hollybike.api.types.auth.TSignup
import hollybike.api.types.user.EUserScope
import io.kotest.matchers.shouldBe
import io.kotest.matchers.shouldNotBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import io.ktor.client.statement.*
import java.sql.DriverManager

class AuthenticationTest : IntegrationSpec({
	context("Login user") {
		test("Should not login because the user does not exists") {
			onPremiseTestApp {
				it.post("/api/auth/login") {
					contentType(ContentType.Application.Json)
					setBody(TLogin(UserStore.unknown.value, "test"))
				}.apply {
					status shouldBe HttpStatusCode.NotFound
					bodyAsText() shouldBe "Utilisateur inconnu"
				}
			}
		}

		test("Should not login because of bad credentials") {
			onPremiseTestApp {
				it.post("/api/auth/login") {
					contentType(ContentType.Application.Json)
					setBody(TLogin(UserStore.root.value, "password"))
				}.apply {
					status shouldBe HttpStatusCode.Unauthorized
					bodyAsText() shouldBe "Mauvais mot de passe"
				}
			}
		}

		test("Should not login because the user is disabled") {
			onPremiseTestApp {
				it.post("/api/auth/login") {
					contentType(ContentType.Application.Json)
					setBody(TLogin(UserStore.disabled1.value, "test"))
				}.apply {
					status shouldBe HttpStatusCode.Forbidden
				}
			}
		}

		test("Should not login because the association is disabled") {
			onPremiseTestApp {
				it.post("/api/auth/login") {
					contentType(ContentType.Application.Json)
					setBody(TLogin(UserStore.user6.value, "test"))
				}.apply {
					status shouldBe HttpStatusCode.Forbidden
				}
			}
		}

		test("Should login the user and return the token") {
			onPremiseTestApp {
				it.post("/api/auth/login") {
					contentType(ContentType.Application.Json)
					setBody(TLogin(UserStore.root.value, "test"))
				}.apply {
					status shouldBe HttpStatusCode.OK
					body<TAuthInfo>().token shouldNotBe null
				}
			}
		}
	}

	context("Mobile sessions") {
		test("Concurrent retries recover one rotation, and older requests cannot advance it") {
			onPremiseTestApp { client ->
				val login = client.post("/api/auth/login") {
					contentType(ContentType.Application.Json)
					setBody(TLogin(UserStore.root.value, "test"))
				}.body<TAuthInfo>()
				suspend fun renew(session: TAuthInfo, id: String?) = client.patch("/api/auth/refresh") {
					contentType(ContentType.Application.Json)
					setBody(TRefresh(session.deviceId, session.refreshToken, id))
				}
				val requestId = "a".repeat(43)
				val different = "b".repeat(43)
				renew(login, "invalid").status shouldBe HttpStatusCode.BadRequest
				val responses = coroutineScope {
					List(3) { async { renew(login, requestId).body<TAuthInfo>() } }.awaitAll()
				}
				val rotated = responses.first()
				(rotated.refreshToken != login.refreshToken) shouldBe true
				responses.all { it.refreshToken == rotated.refreshToken && it.deviceId == login.deviceId } shouldBe true
				renew(login, different).apply {
					status shouldBe HttpStatusCode.Forbidden
					bodyAsText() shouldBe "invalid_session"
				}
				renew(login, null).status shouldBe HttpStatusCode.Forbidden
				renew(rotated.copy(deviceId = "other"), different).status shouldBe HttpStatusCode.Forbidden
				val next = renew(rotated, different).body<TAuthInfo>()
				renew(login, requestId).status shouldBe HttpStatusCode.Forbidden
				client.get("/api/users/me") { bearerAuth(next.token) }.status shouldBe HttpStatusCode.OK
				val legacy = renew(next, null).body<TAuthInfo>()
				renew(next, null).status shouldBe HttpStatusCode.Forbidden

				// Simulate active use beyond a month, then a genuinely idle device.
				DriverManager.getConnection(database.jdbcUrl, database.username, database.password).use { db ->
					fun idleFor(days: Int) {
						db.prepareStatement("UPDATE tokens SET last_use = CURRENT_TIMESTAMP - (? * INTERVAL '1 day') WHERE device = ?").use {
							it.setInt(1, days)
							it.setString(2, login.deviceId)
							it.executeUpdate() shouldBe 1
						}
					}
					idleFor(29)
					val active = renew(legacy, "c".repeat(43)).body<TAuthInfo>()
					db.prepareStatement("SELECT last_use > CURRENT_TIMESTAMP - INTERVAL '1 minute' FROM tokens WHERE device = ?").use {
						it.setString(1, login.deviceId)
						it.executeQuery().use { rows ->
							rows.next() shouldBe true
							rows.getBoolean(1) shouldBe true
						}
					}
					idleFor(29)
					val stillActive = renew(active, "d".repeat(43)).body<TAuthInfo>()
					idleFor(31)
					renew(stillActive, "e".repeat(43)).status shouldBe HttpStatusCode.Forbidden
				}
			}
		}
	}

	context("Sign up user") {
		test("Preview verifies the club and role without consuming the invitation") {
			onPremiseTestApp { client ->
				val link = generateInvitation(client, UserStore.admin1)
				val proof = TInvitationProof(
					link["verify"]!!, link["association"]!!.toInt(), EUserScope.User, link["invitation"]!!.toInt()
				)
				suspend fun preview(value: TInvitationProof) = client.post("/api/auth/invitation-preview") {
					contentType(ContentType.Application.Json)
					setBody(value)
				}
				preview(proof.copy(role = EUserScope.Admin)).status shouldBe HttpStatusCode.Gone
				preview(proof.copy(verify = "bad")).status shouldBe HttpStatusCode.Gone
				repeat(2) {
					val result = preview(proof)
					result.status shouldBe HttpStatusCode.OK
					result.headers[HttpHeaders.CacheControl] shouldBe "no-store"
					val club = result.body<TInvitationPreview>()
					club.name.isNotBlank() shouldBe true
					club.role shouldBe EUserScope.User
				}
				suspend fun signup(email: String) = client.post("/api/auth/signin") {
					contentType(ContentType.Application.Json)
					setBody(TSignup(email, "Test1234", "new_account", proof.verify, proof.association, proof.role, proof.invitation))
				}
				signup(UserStore.new.value).status shouldBe HttpStatusCode.OK
				preview(proof).status shouldBe HttpStatusCode.Gone
				val rejected = "rejected@example.com"
				signup(rejected).status shouldBe HttpStatusCode.NotFound
				client.post("/api/auth/login") {
					contentType(ContentType.Application.Json)
					setBody(TLogin(rejected, "Test1234"))
				}.status shouldBe HttpStatusCode.NotFound
			}
		}

		test("Should sign up the user to the association") {
			onPremiseTestApp {
				val invitation = generateInvitation(it, UserStore.admin1)

				it.post("/api/auth/signin") {
					contentType(ContentType.Application.Json)
					setBody(
						TSignup(
							email = UserStore.new.value,
							password = "Test1234",
							username = "new_account",
							verify = invitation["verify"]!!,
							association = invitation["association"]!!.toInt(),
							role = EUserScope.User,
							invitation = invitation["invitation"]!!.toInt()
						)
					)
				}.apply {
					status shouldBe HttpStatusCode.OK
					body<TAuthInfo>().token shouldNotBe null
				}
			}
		}

		test("Should not sign up the user with invalid email address") {
			onPremiseTestApp {
				val invitation = generateInvitation(it, UserStore.admin1)

				it.post("/api/auth/signin") {
					contentType(ContentType.Application.Json)
					setBody(
						TSignup(
							email = "invalid_email",
							password = "test",
							username = "new_account",
							verify = invitation["verify"]!!,
							association = invitation["association"]!!.toInt(),
							role = EUserScope.User,
							invitation = invitation["invitation"]!!.toInt()
						)
					)
				}.apply {
					status shouldBe HttpStatusCode.BadRequest
					bodyAsText() shouldBe "Email invalide"
				}
			}
		}

		listOf("test", "TEST", "Test", "Test123").forEach { password ->
			test("Should not sign up user if the password is invalid $password") {
				onPremiseTestApp {
					val invitation = generateInvitation(it, UserStore.admin1)

					it.post("/api/auth/signin") {
						contentType(ContentType.Application.Json)
						setBody(
							TSignup(
								email = UserStore.new.value,
								password = password,
								username = "new_account",
								verify = invitation["verify"]!!,
								association = invitation["association"]!!.toInt(),
								role = EUserScope.User,
								invitation = invitation["invitation"]!!.toInt()
							)
						)
					}.apply {
						status shouldBe HttpStatusCode.BadRequest
					}
				}
			}
		}

		test("Should not sign up the user if the email is already used") {
			onPremiseTestApp {
				val invitation = generateInvitation(it, UserStore.admin1)

				it.post("/api/auth/signin") {
					contentType(ContentType.Application.Json)
					setBody(
						TSignup(
							email = UserStore.user1.value,
							password = "Test1234",
							username = "new_account",
							verify = invitation["verify"]!!,
							association = invitation["association"]!!.toInt(),
							role = EUserScope.User,
							invitation = invitation["invitation"]!!.toInt()
						)
					)
				}.apply {
					status shouldBe HttpStatusCode.Conflict
					bodyAsText() shouldBe "L'utilisateur existe déjà"
				}
			}
		}

		test("Should not sign up the user with bad invitation id") {
			onPremiseTestApp {
				val invitation = generateInvitation(it, UserStore.admin1)

				it.post("/api/auth/signin") {
					contentType(ContentType.Application.Json)
					setBody(
						TSignup(
							email = UserStore.new.value,
							password = "test",
							username = "new_account",
							verify = invitation["verify"]!!,
							association = invitation["association"]!!.toInt(),
							role = EUserScope.User,
							invitation = 20
						)
					)
				}.apply {
					status shouldBe HttpStatusCode.Unauthorized
				}
			}
		}

		test("Should not sign up the user with bad association id") {
			onPremiseTestApp {
				val invitation = generateInvitation(it, UserStore.admin1)

				it.post("/api/auth/signin") {
					contentType(ContentType.Application.Json)
					setBody(
						TSignup(
							email = UserStore.new.value,
							password = "test",
							username = "new_account",
							verify = invitation["verify"]!!,
							association = 20,
							role = EUserScope.User,
							invitation = invitation["invitation"]!!.toInt()
						)
					)
				}.apply {
					status shouldBe HttpStatusCode.Unauthorized
				}
			}
		}

		test("Should not sign up the user with bad user scope") {
			onPremiseTestApp {
				val invitation = generateInvitation(it, UserStore.admin1)

				it.post("/api/auth/signin") {
					contentType(ContentType.Application.Json)
					setBody(
						TSignup(
							email = UserStore.new.value,
							password = "test",
							username = "new_account",
							verify = invitation["verify"]!!,
							association = invitation["association"]!!.toInt(),
							role = EUserScope.Admin,
							invitation = invitation["invitation"]!!.toInt()
						)
					)
				}.apply {
					status shouldBe HttpStatusCode.Unauthorized
				}
			}
		}

		test("Should not sign up the user with bad verify signature") {
			onPremiseTestApp {
				val invitation = generateInvitation(it, UserStore.admin1)

				it.post("/api/auth/signin") {
					contentType(ContentType.Application.Json)
					setBody(
						TSignup(
							email = UserStore.new.value,
							password = "test",
							username = "new_account",
							verify = "invalid_signature",
							association = invitation["association"]!!.toInt(),
							role = EUserScope.User,
							invitation = invitation["invitation"]!!.toInt()
						)
					)
				}.apply {
					status shouldBe HttpStatusCode.Unauthorized
				}
			}
		}

		test("Should not sign up the user with used invitation") {
			onPremiseTestApp {
				val invitation = generateInvitation(it, UserStore.admin1, maxUses = 0)

				it.post("/api/auth/signin") {
					contentType(ContentType.Application.Json)
					setBody(
						TSignup(
							email = UserStore.new.value,
							password = "test",
							username = "new_account",
							verify = invitation["verify"]!!,
							association = invitation["association"]!!.toInt(),
							role = EUserScope.User,
							invitation = invitation["invitation"]!!.toInt()
						)
					)
				}.apply {
					status shouldBe HttpStatusCode.BadRequest
					bodyAsText() shouldBe "Le mot de passe doit faire 8 caractère minimum"
				}
			}
		}
	}
})


