package hollybike.api.types.expense

import kotlinx.serialization.Serializable

@Serializable
data class ExpenseShare(val user: Int, val amount: Int? = null)

@Serializable
data class ExpenseSplit(
	val mode: String,
	val payer: Int? = null,
	val shares: List<ExpenseShare> = emptyList()
)

@Serializable
data class ExpenseMember(val id: Int, val name: String, val active: Boolean)

@Serializable
data class Transfer(val from: Int, val to: Int, val amount: Long)

@Serializable
data class PersonalExpense(val id: Int, val name: String, val paid: Int, val share: Int)

@Serializable
data class ExpenseStatement(
	val me: Int,
	val manager: Boolean,
	val members: List<ExpenseMember>,
	val entries: List<PersonalExpense>,
	val transfers: List<Transfer>,
	val paid: Long,
	val share: Long
)
