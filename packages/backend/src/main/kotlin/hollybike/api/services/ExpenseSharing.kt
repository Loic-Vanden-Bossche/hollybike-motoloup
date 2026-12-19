package hollybike.api.services

import hollybike.api.types.expense.*
import java.util.TreeMap
import java.util.TreeSet

class InvalidSplit(message: String) : Exception(message)

internal data class AllocatedExpense(val id: Int, val name: String, val amount: Int, val split: ExpenseSplit)

internal object ExpenseSharing {
	// Freeze each share in cents at write time. Joining or leaving later must
	// never redistribute a receipt. A missing split is a legacy budget item.
	fun allocate(amount: Int, input: ExpenseSplit, active: Set<Int>): ExpenseSplit? {
		if (input.mode == "budget" && input.payer == null && input.shares.isEmpty()) return null
		if (input.payer !in active) throw InvalidSplit("Choisissez un payeur inscrit à la sortie.")
		val shares = input.shares.sortedBy { it.user }
		val n = shares.size
		if (n == 0 || shares.any { it.user !in active } || shares.distinctBy { it.user }.size != n) {
			throw InvalidSplit("Chaque bénéficiaire doit être inscrit et sélectionné une seule fois.")
		}
		if (amount < n) throw InvalidSplit("Prévoyez au moins un centime par personne.")
		when (input.mode) {
			"individual" -> if (n != 1) throw InvalidSplit("Choisissez un bénéficiaire.")
			"equal", "custom" -> if (n < 2) throw InvalidSplit("Choisissez au moins deux bénéficiaires.")
			else -> throw InvalidSplit("Répartition inconnue.")
		}
		if (input.mode == "custom") {
			if (shares.any { (it.amount ?: 0) <= 0 } || shares.sumOf { it.amount!!.toLong() } != amount.toLong()) {
				throw InvalidSplit("Les parts doivent être positives et correspondre au montant exact.")
			}
			return input.copy(shares = shares)
		}
		return input.copy(shares = shares.mapIndexed { i, part ->
			part.copy(amount = amount / n + if (i < amount % n) 1 else 0)
		})
	}

	fun statement(
		me: Int,
		manager: Boolean,
		members: List<ExpenseMember>,
		expenses: List<AllocatedExpense>
	): ExpenseStatement {
		val net = mutableMapOf<Int, Long>()
		val entries = mutableListOf<PersonalExpense>()
		for ((id, name, amount, split) in expenses) {
			val payer = requireNotNull(split.payer)
			net[payer] = net.getOrDefault(payer, 0L) + amount
			var share = 0
			for (part in split.shares) {
				val cost = requireNotNull(part.amount)
				net[part.user] = net.getOrDefault(part.user, 0L) - cost
				if (part.user == me) share = cost
			}
			val paid = if (payer == me) amount else 0
			if (share > 0 || paid > 0) entries.add(PersonalExpense(id, name, paid, share))
		}
		// Net the whole event first, then restrict what is sent to each rider.
		val transfers = settle(net).filter { manager || it.from == me || it.to == me }
		val visible = transfers.flatMapTo(mutableSetOf(me)) { listOf(it.from, it.to) }
		val people = members.filter { if (manager) it.active || it.id in net else it.id in visible }
		return ExpenseStatement(me, manager, people, entries, transfers,
			entries.sumOf { it.paid.toLong() }, entries.sumOf { it.share.toLong() })
	}

	// Clear exact pairs first, then match the largest outstanding balances.
	// Each transfer closes at least one account. Stable IDs break ties.
	private fun settle(net: Map<Int, Long>): List<Transfer> {
		val debts = TreeMap<Long, TreeSet<Int>>()
		val credits = TreeMap<Long, TreeSet<Int>>()
		fun add(user: Int, amount: Long) {
			if (amount == 0L) return
			val side = if (amount < 0) debts else credits
			side.getOrPut(kotlin.math.abs(amount)) { TreeSet() }.add(user)
		}
		fun take(side: TreeMap<Long, TreeSet<Int>>, amount: Long): Int {
			val accounts = side.getValue(amount)
			val user = accounts.pollFirst()!!
			if (accounts.isEmpty()) side.remove(amount)
			return user
		}
		net.forEach { (id, amount) -> add(id, amount) }
		val result = mutableListOf<Transfer>()
		val exact = TreeSet(debts.keys.intersect(credits.keys))
		while (debts.isNotEmpty()) {
			val match = if (exact.isEmpty()) null else exact.last()
			val debt = match ?: debts.lastKey()
			val credit = match ?: credits.lastKey()
			val from = take(debts, debt)
			val to = take(credits, credit)
			val amount = minOf(debt, credit)
			result.add(Transfer(from, to, amount))
			add(from, amount - debt)
			add(to, credit - amount)
			if (debt !in debts || debt !in credits) exact.remove(debt)
			val remainder = kotlin.math.abs(credit - debt)
			if (remainder in debts && remainder in credits) exact.add(remainder)
		}
		return result
	}
}
