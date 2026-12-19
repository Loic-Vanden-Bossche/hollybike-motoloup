package hollybike.api

import hollybike.api.base.*
import hollybike.api.stores.EventStore
import hollybike.api.stores.UserStore
import hollybike.api.types.expense.*
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.client.request.forms.*
import io.ktor.client.statement.*
import io.ktor.http.*
import kotlin.time.Clock

class ExpenseApiTest : IntegrationSpec({
	test("event expenses persist, stay private and recalculate after edits and deletion") {
		onPremiseTestApp { client ->
			val event = EventStore.event2Asso1User1.id
			val organizer = UserStore.user1
			val member = UserStore.user2
			val split = ExpenseSplit("equal", organizer.id, listOf(ExpenseShare(member.id), ExpenseShare(organizer.id)))
			val meal = TNewExpense("Déjeuner", "Private receipt", Clock.System.now(), 1001, event, split)
			suspend fun create(item: TNewExpense, user: Pair<Int, String> = organizer) = client.post("/api/expenses") {
				auth(user)
				contentType(ContentType.Application.Json)
				setBody(item)
			}
			suspend fun balance(user: Pair<Int, String>) = client.get("/api/events/$event/expenses/balance") { auth(user) }
			create(meal, member).status shouldBe HttpStatusCode.Forbidden
			create(meal.copy(split = split.copy(payer = UserStore.user3.id))).status shouldBe HttpStatusCode.BadRequest
			create(meal.copy(split = null, name = "Association")).status shouldBe HttpStatusCode.Created
			val expense = create(meal).apply { status shouldBe HttpStatusCode.Created }.body<TExpense>()
			expense.split?.shares?.map { it.amount } shouldBe listOf(501, 500)
			val picture = requireNotNull(javaClass.classLoader.getResourceAsStream("profile.jpg")).use { it.readBytes() }
			val withProof = client.put("/api/expenses/${expense.id}/proof") {
				auth(organizer)
				setBody(MultiPartFormDataContent(formData {
					append("proof", picture, Headers.build {
						append(HttpHeaders.ContentType, "image/jpeg")
						append(HttpHeaders.ContentDisposition, "filename=receipt.jpg")
					})
				}))
			}.apply { status shouldBe HttpStatusCode.OK }.body<TExpense>()
			withProof.split shouldBe expense.split
			(withProof.proof != null) shouldBe true
			val details = "/api/events/$event/details"
			client.get(details) { auth(organizer) }.bodyAsText().contains("Private receipt") shouldBe true
			client.get(details) { auth(member) }.apply {
				status shouldBe HttpStatusCode.OK
				bodyAsText().contains("Private receipt") shouldBe false
			}
			balance(UserStore.user3).status shouldBe HttpStatusCode.NotFound
			client.get("/api/expenses/${expense.id}") { auth(member) }.status shouldBe HttpStatusCode.NotFound
			val rider = balance(member)
			rider.status shouldBe HttpStatusCode.OK
			rider.bodyAsText().contains("Private receipt") shouldBe false
			val statement = rider.body<ExpenseStatement>()
			statement.entries shouldBe listOf(PersonalExpense(expense.id, meal.name, 0, 500))
			statement.transfers shouldBe listOf(Transfer(member.id, organizer.id, 500))
			statement.manager shouldBe false
			suspend fun edit(data: TUpdateExpense) = client.patch("/api/expenses/${expense.id}") {
				auth(organizer)
				contentType(ContentType.Application.Json)
				setBody(data)
			}
			edit(TUpdateExpense(amount = 5000)).status shouldBe HttpStatusCode.BadRequest
			edit(TUpdateExpense(name = "Repas")).body<TExpense>().split shouldBe expense.split
			val custom = ExpenseSplit("custom", member.id, listOf(ExpenseShare(member.id, 200), ExpenseShare(organizer.id, 800)))
			edit(TUpdateExpense(amount = 1000, split = custom)).status shouldBe HttpStatusCode.OK
			balance(organizer).body<ExpenseStatement>().transfers shouldBe listOf(Transfer(organizer.id, member.id, 800))
			edit(TUpdateExpense(split = ExpenseSplit("budget"))).body<TExpense>().split shouldBe null
			balance(member).body<ExpenseStatement>().entries.isEmpty() shouldBe true
			edit(TUpdateExpense(split = split)).status shouldBe HttpStatusCode.OK
			client.delete("/api/expenses/${expense.id}") { auth(organizer) }.status shouldBe HttpStatusCode.NoContent
			balance(member).body<ExpenseStatement>().transfers.isEmpty() shouldBe true
		}
	}
})
