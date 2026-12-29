/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.services

import hollybike.api.exceptions.BadAmountException
import hollybike.api.exceptions.CannotCreateExpenseException
import hollybike.api.exceptions.EventNotFoundException
import hollybike.api.exceptions.NotAllowedException
import hollybike.api.repository.*
import hollybike.api.services.storage.StorageService
import hollybike.api.types.event.participation.EEventRole
import hollybike.api.types.expense.*
import hollybike.api.types.user.EUserScope
import hollybike.api.utils.search.Filter
import hollybike.api.utils.search.FilterMode
import hollybike.api.utils.search.SearchParam
import hollybike.api.utils.search.applyParam
import io.ktor.http.*
import kotlinx.coroutines.ensureActive
import org.jetbrains.exposed.v1.dao.load
import org.jetbrains.exposed.v1.dao.with
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.core.SortOrder
import org.jetbrains.exposed.v1.core.eq
import org.jetbrains.exposed.v1.core.innerJoin
import org.jetbrains.exposed.v1.jdbc.selectAll
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.util.*

class ExpenseService(
	private val db: Database,
	private val eventService: EventService,
	private val storageService: StorageService
) {
	private infix fun Expense?.getIfAllowed(caller: User) =
		this?.takeIf { authorizeBudget(caller, it.event) }

	fun authorizeBudget(caller: User, event: Event): Boolean = when (caller.scope) {
		EUserScope.Root -> true
		EUserScope.Admin -> event.association.id == caller.association.id
		EUserScope.User -> event.participants.any { it.isJoined && it.user.id == caller.id && it.role == EEventRole.Organizer }
	}

	fun getExpense(caller: User, id: Int): Expense? = transaction(db) {
		Expense.findById(id)?.load(Expense::event) getIfAllowed caller
	}

	fun getEventExpense(caller: User, event: Event): List<Expense>? = transaction(db) {
		if (authorizeBudget(caller, event)) {
			Expense.find { Expenses.event eq event.id }.orderBy(Expenses.date to SortOrder.ASC).toList()
		} else {
			null
		}
	}

	fun getAll(caller: User, searchParam: SearchParam): List<Expense> {
		val param = if (caller.scope == EUserScope.Admin) {
			searchParam.copy(
				filter = searchParam.filter.toMutableList().apply {
					add(Filter(Events.association, caller.association.id.value.toString(), FilterMode.EQUAL))
				}
			)
		} else {
			searchParam
		}
		return transaction(db) {
			Expense.wrapRows(
				Expenses
					.innerJoin(Events, { event }, { Events.id })
					.selectAll()
					.applyParam(param)
			).with(Expense::event).toList()
		}
	}

	fun getAllCount(caller: User, searchParam: SearchParam): Long {
		val param = if (caller.scope == EUserScope.Admin) {
			searchParam.copy(
				filter = searchParam.filter.toMutableList().apply {
					add(Filter(Events.association, caller.association.id.value.toString(), FilterMode.EQUAL))
				}
			)
		} else {
			searchParam
		}
		return transaction(db) {
			Expenses
				.innerJoin(Events, { event }, { Events.id })
				.selectAll()
				.applyParam(param, false)
				.count()
		}
	}

	fun balance(caller: User, id: Int) = statement(caller, id)

	internal fun statement(caller: User, id: Int, change: PaymentChange? = null): ExpenseStatement? = transaction(db) {
		val sql = connection.connection as java.sql.Connection
		if (change != null) sql.lockPayments(id)
		val event = eventService.getEvent(caller, id) ?: return@transaction null
		val manager = authorizeBudget(caller, event)
		val members = event.participants.map {
			ExpenseMember(it.user.id.value, it.user.username, it.isJoined)
		}
		if (!manager && members.none { it.id == caller.id.value && it.active }) return@transaction null
		val rows = Expense.find { Expenses.event eq id }.orderBy(Expenses.date to SortOrder.DESC).mapNotNull { e ->
			e.split?.let { AllocatedExpense(e.id.value, e.name, e.amount, it) }
		}
		val me = caller.id.value
		val benefits = if (manager) sql.benefits(id, me) else emptyList()
		fun current() = ExpenseSharing.statement(me, manager, members, rows, sql.payments(id), benefits)
		val before = current()
		if (change == null) return@transaction before
		sql.recordPayment(id, change, before)
		current()
	}

	private fun Event.allocate(amount: Int, split: ExpenseSplit, user: Int, sql: java.sql.Connection): ExpenseSplit? {
		if (split.service != null) {
			if (sql.benefits(id.value, user).none { it.id == split.service }) {
				throw InvalidSplit("Cette prestation ne fait plus partie du voyage.")
			}
		}
		return ExpenseSharing.allocate(
			amount, split, participants.filter { it.isJoined }.mapTo(mutableSetOf()) { it.user.id.value }
		)
	}

	fun createExpense(caller: User, newExpense: TNewExpense): Result<Expense> = transaction(db) {
		val event = eventService.getEvent(caller, newExpense.event)
			?: return@transaction Result.failure(EventNotFoundException())
		if (!authorizeBudget(caller, event)) return@transaction Result.failure(CannotCreateExpenseException())
		if (newExpense.amount < 1) return@transaction Result.failure(BadAmountException())
		val allocation = try {
			newExpense.split?.let { event.allocate(newExpense.amount, it, caller.id.value, connection.connection as java.sql.Connection) }
		} catch (e: InvalidSplit) {
			return@transaction Result.failure(e)
		}
		Result.success(Expense.new {
			name = newExpense.name
			description = newExpense.description
			date = newExpense.date
			amount = newExpense.amount
			this.event = event
			split = allocation
		})
	}

	fun updateExpense(caller: User, expense: Expense, update: TUpdateExpense): Result<Expense> = transaction(db) {
		val row = Expense.find { Expenses.id eq expense.id }.forUpdate().firstOrNull()
			?: return@transaction Result.failure(NotAllowedException())
		if (!authorizeBudget(caller, row.event)) return@transaction Result.failure(NotAllowedException())
		val amount = update.amount ?: row.amount
		val allocation = try {
			when {
				amount < 1 -> throw InvalidSplit("Le montant doit être positif.")
				amount == row.amount && (update.split == null || update.split == row.split) -> row.split
				update.split != null -> row.event.allocate(amount, update.split, caller.id.value, connection.connection as java.sql.Connection)
				row.split != null -> throw InvalidSplit("Vérifiez la répartition avant de modifier le montant.")
				else -> null
			}
		} catch (e: InvalidSplit) {
			return@transaction Result.failure(e)
		}
		update.name?.let { row.name = it }
		update.description?.let { row.description = it }
		update.date?.let { row.date = it }
		row.amount = amount
		row.split = allocation
		Result.success(row)
	}

	suspend fun deleteExpense(caller: User, expense: Expense): Result<Unit> {
		if(!authorizeBudget(caller, expense.event)) {
			return Result.failure(NotAllowedException())
		}
		transaction(db) { expense.delete() }
		expense.proof?.let {
			storageService.delete(it)
		}
		return Result.success(Unit)
	}

	suspend fun uploadProof(caller: User, expense: Expense, data: ByteArray, contentType: ContentType): Result<Expense> {
		if(!authorizeBudget(caller, expense.event)) {
			return Result.failure(NotAllowedException())
		}

		val previous = expense.proof
		val uuid = UUID.randomUUID().toString()
		val path = "e/${expense.event.id}/e/${expense.id}/p-$uuid"
		storageService.store(data, path, contentType.toString())

		transaction(db) {
			expense.proof = path
		}
		// Keep the previous receipt available if the upload or database write fails.
		if (previous != null) {
			try {
				storageService.delete(previous)
			} catch (e: Exception) {
				kotlinx.coroutines.currentCoroutineContext().ensureActive()
				// The new proof is already saved. Do not retry the whole expense.
			}
		}
		return Result.success(expense)
	}
}


