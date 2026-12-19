package hollybike.api

import hollybike.api.services.*
import hollybike.api.types.expense.*
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import kotlin.random.Random

class ExpenseSharingTest : FunSpec({
	val people = (1..5).map { ExpenseMember(it, "Rider $it", true) }
	val active = (1..5).toSet()
	fun split(mode: String, payer: Int, vararg users: Int) =
		ExpenseSplit(mode, payer, users.map { ExpenseShare(it) })

	test("budget items are not loans and equal shares are deterministic to the last cent") {
		ExpenseSharing.allocate(1, ExpenseSplit("budget"), active) shouldBe null
		val parts = ExpenseSharing.allocate(1001, split("equal", 4, 3, 1, 2), active)!!
		parts.shares shouldBe listOf(ExpenseShare(1, 334), ExpenseShare(2, 334), ExpenseShare(3, 333))
	}
	test("rejects foreign, repeated and inactive users, wrong sums, overflow and zero shares") {
		for (bad in listOf(
			split("equal", 6, 1, 2), split("equal", 1, 2, 6), split("individual", 1, 2, 3),
			split("equal", 2, 1, 1), split("custom", 1, 1, 2), split("equal", 1, 1),
			ExpenseSplit("custom", 1, listOf(ExpenseShare(1, 99), ExpenseShare(2, 2))),
			ExpenseSplit("custom", 1, listOf(ExpenseShare(1, 100), ExpenseShare(2, 0))),
			ExpenseSplit("custom", 1, listOf(ExpenseShare(1, Int.MAX_VALUE), ExpenseShare(2, Int.MAX_VALUE), ExpenseShare(3, 102)))
		)) shouldThrow<InvalidSplit> { ExpenseSharing.allocate(100, bad, active) }
		shouldThrow<InvalidSplit> { ExpenseSharing.allocate(1, split("equal", 1, 1, 2), active) }
	}
	test("personal statement hides unrelated transfers and keeps historical shares after a departure") {
		val rows = listOf(
			AllocatedExpense(1, "Lunch", 6000, ExpenseSplit("custom", 1,
				listOf(ExpenseShare(1, 1750), ExpenseShare(2, 2750), ExpenseShare(3, 1500)))),
			AllocatedExpense(2, "Fuel", 900, split("individual", 5, 4).copy(shares = listOf(ExpenseShare(4, 900))))
		)
		val statement = ExpenseSharing.statement(1, false, people.map { it.copy(active = it.id != 3) }, rows)
		statement.paid - statement.share shouldBe 4250L
		statement.transfers shouldBe listOf(Transfer(2, 1, 2750), Transfer(3, 1, 1500))
		statement.members.map { it.id } shouldBe listOf(1, 2, 3)
		statement.entries.map { it.name } shouldBe listOf("Lunch")
		ExpenseSharing.statement(1, true, people, rows).transfers.size shouldBe 3
	}
	test("opposite payments cancel, including amounts beyond Int totals") {
		fun loan(a: Int, b: Int) = AllocatedExpense(1, "X", Int.MAX_VALUE,
			ExpenseSplit("individual", a, listOf(ExpenseShare(b, Int.MAX_VALUE))))
		val loans = listOf(loan(1, 2), loan(1, 2), loan(3, 4), loan(4, 3))
		ExpenseSharing.statement(1, true, people, loans).transfers shouldBe listOf(Transfer(2, 1, 4294967294))
	}
	test("settlements conserve every cent in either order with at most n-1 transfers") {
		val rng = Random(42)
		repeat(100) {
			val accounts = LongArray(6)
			val rows = List(25) { i ->
				val payer = rng.nextInt(1, 6)
				val cost = rng.nextInt(5, 50000)
				val part = ExpenseSharing.allocate(cost, split("equal", payer, *active.shuffled(rng).take(rng.nextInt(2, 6)).toIntArray()), active)!!
				accounts[payer] += cost.toLong()
				part.shares.forEach { accounts[it.user] -= it.amount!!.toLong() }
				AllocatedExpense(i, "x", cost, part)
			}
			val payments = ExpenseSharing.statement(1, true, people, rows).transfers
			payments shouldBe ExpenseSharing.statement(1, true, people, rows.reversed()).transfers
			(payments.size < active.size) shouldBe true
			for (p in payments) {
				accounts[p.from] += p.amount
				accounts[p.to] -= p.amount
			}
			accounts.all { it == 0L } shouldBe true
		}
	}
})
