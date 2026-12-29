/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.repository

import hollybike.api.signatureService
import hollybike.api.types.association.EAssociationsStatus
import hollybike.api.utils.search.Mapper
import org.jetbrains.exposed.v1.dao.IntEntity
import org.jetbrains.exposed.v1.dao.IntEntityClass
import org.jetbrains.exposed.v1.core.dao.id.EntityID
import org.jetbrains.exposed.v1.core.dao.id.IntIdTable

object Associations : IntIdTable("associations", "id_association") {
	val name = varchar("name", 1_000)
	val status = integer("status").default(1)
	val branding = text("branding").default("{}")
	val brandEffect = varchar("brand_effect", 16).nullable()
	val brandEffectIntensity = integer("brand_effect_intensity").nullable()
	val picture = varchar("picture", 2_048).nullable().default(null)
	val updateDefaultUser = bool("update_default_user").default(false)
	val updateAssociation = bool("update_association").default(false)
	val createInvitation = bool("create_invitation").default(false)
}

class Association(id: EntityID<Int>) : IntEntity(id) {
	companion object : IntEntityClass<Association>(Associations)

	var name by Associations.name
	var status by Associations.status.transform({ it.value }, { EAssociationsStatus[it] })
	var branding by Associations.branding
	var brandEffect by Associations.brandEffect
	var brandEffectIntensity by Associations.brandEffectIntensity
	var picture by Associations.picture
	val signedPicture by Associations.picture.transform({ it }, { it?.let { signatureService.sign(it) } })
	var updateDefaultUser by Associations.updateDefaultUser
	var updateAssociation by Associations.updateAssociation
	var createInvitation by Associations.createInvitation
}

val associationMapper: Mapper = mapOf(
	"id_association" to Associations.id,
	"name" to Associations.name,
	"status" to Associations.status
)


