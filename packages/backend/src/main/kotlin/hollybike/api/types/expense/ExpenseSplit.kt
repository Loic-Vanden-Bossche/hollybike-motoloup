package hollybike.api.types.expense

import kotlinx.serialization.Serializable

@Serializable
data class ExpenseShare(val user: Int, val amount: Int? = null)

@Serializable
data class ExpenseSplit(
	val mode: String,
	val payer: Int? = null,
	val shares: List<ExpenseShare> = emptyList(),
	val service: Int? = null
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
	val share: Long,
	val net: Long,
	val suggestions: List<Transfer>,
	val payments: List<Payment>,
	val benefits: List<Benefit>
)

@Serializable
data class Payment(val id: Int, val from: Int, val to: Int, val amount: Int, val at: Long, val received: Long?)

@Serializable
data class Benefit(val id: Int, val day: Int, val date: String, val name: String, val kind: String, val users: List<Int>)

@Serializable
internal data class PaymentChange(
	val action: String, val id: Int? = null, val to: Int? = null,
	val amount: Int? = null, val at: Long? = null, val requestId: String? = null
)
