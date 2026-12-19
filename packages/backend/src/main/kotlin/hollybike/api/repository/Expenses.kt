/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.repository

import hollybike.api.database.now
import hollybike.api.types.expense.ExpenseSplit
import kotlinx.serialization.json.Json
import hollybike.api.signatureService
import hollybike.api.utils.search.Mapper
import kotlin.time.Clock
import org.jetbrains.exposed.v1.dao.IntEntity
import org.jetbrains.exposed.v1.dao.IntEntityClass
import org.jetbrains.exposed.v1.core.dao.id.EntityID
import org.jetbrains.exposed.v1.core.dao.id.IntIdTable
import org.jetbrains.exposed.v1.datetime.timestamp

object Expenses : IntIdTable("expenses", "id_expense") {
	val name = varchar("name", 2_048)
	val description = text("description").nullable().default(null)
	val date = timestamp("date").defaultExpression(now())
	val amount = integer("amount")
	val event = reference("event", Events)
	val split = text("split").nullable()
	val proof = varchar("proof", 2_048).nullable().default(null)
}

class Expense(id: EntityID<Int>) : IntEntity(id) {
	var name by Expenses.name
	var description by Expenses.description
	var date by Expenses.date
	var amount by Expenses.amount
	var event by Event referencedOn Expenses.event
	var proof by Expenses.proof
	var split by Expenses.split.transform(
		{ value: ExpenseSplit? -> value?.let { Json.encodeToString(it) } },
		{ raw -> raw?.let { Json.decodeFromString<ExpenseSplit>(it) } }
	)
	val proofSigned by Expenses.proof.transform({ it }, { it?.let { s -> signatureService.sign(s) } })

	companion object: IntEntityClass<Expense>(Expenses)
}

val expenseMapper: Mapper = mapOf(
	"expense_name" to Expenses.name,
	"expense_date" to Expenses.date,
	"amount" to Expenses.amount
)




