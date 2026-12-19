/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.types.expense

import kotlin.time.Instant
import kotlinx.serialization.Serializable

@Serializable
data class TUpdateExpense(
	val name: String? = null,
	val description: String? = null,
	val amount: Int? = null,
	val date: Instant? = null,
	val split: ExpenseSplit? = null
)



