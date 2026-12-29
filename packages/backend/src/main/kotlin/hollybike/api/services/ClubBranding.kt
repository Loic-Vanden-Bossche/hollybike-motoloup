package hollybike.api.services

import hollybike.api.repository.*
import hollybike.api.services.image.ImageMetadataService
import hollybike.api.services.storage.StorageService
import hollybike.api.types.association.*
import hollybike.api.types.user.EUserScope
import hollybike.api.types.user.EUserStatus
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import org.jetbrains.exposed.v1.core.eq
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.select
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import org.slf4j.LoggerFactory
import java.net.URI
import java.util.Base64
import java.util.UUID

internal class BrandConflict : Exception()
internal class BrandForbidden : Exception()
internal class BrandMissing : Exception()

internal class ClubBranding(private val db: Database, private val storage: StorageService) {
    private val slots = setOf("logo", "darkLogo", "compactLogo", "cover", "eventCover")
    private val metadata = ImageMetadataService()

    private fun access(caller: Int, id: Int?, write: Boolean): ClubStudio {
        // Read the membership without loading the association into the DAO cache before FOR UPDATE.
        val user = Users.select(Users.association, Users.scope, Users.status)
            .where { Users.id eq caller }.singleOrNull() ?: throw BrandForbidden()
        val own = user[Users.association].value
        val target = id ?: own
        val scope = EUserScope[user[Users.scope]]
        if (user[Users.status] != EUserStatus.Enabled.value ||
            (scope != EUserScope.Root && own != target) ||
            (write && scope == EUserScope.User)) throw BrandForbidden()
        val club = if (write) Association.find { Associations.id eq target }.forUpdate().firstOrNull()
            else Association.findById(target)
        club ?: throw BrandMissing()
        return ClubStudio(target, club.name, scope != EUserScope.User, club.brandFiles())
    }

    // Only the local, CSP-restricted studio needs inline images. Lists use signed, cacheable URLs.
    suspend fun studio(caller: Int, id: Int?): ClubStudio {
        val snapshot = transaction(db) { access(caller, id, false) }
        val images = snapshot.brand.images.mapNotNull { (slot, path) ->
            val bytes = storage.retrieve(path) ?: return@mapNotNull null
            val mime = if (bytes.firstOrNull() == 0x89.toByte()) "png" else "jpeg"
            slot to ("data:image/$mime;base64," + Base64.getEncoder().encodeToString(bytes))
        }.toMap()
        return snapshot.copy(brand = snapshot.brand.copy(images = images))
    }

    private fun validate(data: ClubBrand, current: ClubBrand): ClubBrand {
        require(data.images.keys.all { it in slots } && data.day.isEmpty() && data.night.isEmpty())
        fun text(input: String, max: Int, multiline: Boolean = false) = input.trim().also {
            require(it.length <= max && it.none { c -> c.isISOControl() && !(multiline && c == '\n') })
        }
        val website = text(data.website, 240)
        if (website.isNotEmpty()) {
            val url = URI.create(website)
            require(url.scheme == "https" && !url.host.isNullOrBlank() && url.rawUserInfo == null)
        }
        val email = text(data.email, 160)
        require(email.isEmpty() || email.matches(Regex("""[A-Za-z0-9._+%-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}""")))
        for (color in listOf(data.accent, data.action)) {
            require(color.isEmpty() || color.matches(Regex("#[0-9A-Fa-f]{6}")))
        }
        val style = data.style
        require(style.isNullOrEmpty() || style == "roadbook" || style == "modern")
        fun label(value: String?, previous: String?, max: Int) =
            (value ?: previous)?.let { text(it, max) }?.takeIf { it.isNotEmpty() }
        return data.copy(
            membersLabel = label(data.membersLabel, current.membersLabel, 32),
            clubLabel = label(data.clubLabel, current.clubLabel, 32),
            meetup = label(data.meetup, current.meetup, 100),
            tagline = text(data.tagline, 80), about = text(data.about, 600, true),
            website = website, email = email, images = emptyMap(),
        ).withEffectSettings(current).withPalette()
    }

    private fun decode(source: String): Pair<String, ByteArray> {
        val mime = source.substringBefore(',').removePrefix("data:").removeSuffix(";base64")
        require(mime == "image/jpeg" || mime == "image/png")
        require(source.startsWith("data:$mime;base64,"))
        val bytes = Base64.getDecoder().decode(source.substringAfter(','))
        require(bytes.size in 32..175000)
        val (w, h) = metadata.getImageDimensions(bytes)
        require(w in 1..2048 && h in 1..2048)
        if (mime == "image/png") {
            require(bytes.first() == 0x89.toByte() && bytes.copyOfRange(bytes.size - 8, bytes.size - 4)
                .contentEquals("IEND".toByteArray()))
        } else {
            require(bytes.first() == 0xff.toByte() && bytes[bytes.size - 2] == 0xff.toByte() && bytes.last() == 0xd9.toByte())
        }
        return mime to bytes
    }

    // Missing keys preserve assets. Empty values explicitly remove them. Never accept a client storage path.
    suspend fun save(caller: Int, id: Int?, data: ClubBrand): Int {
        val snapshot = transaction(db) { access(caller, id, true) }
        if (data.revision != snapshot.brand.revision) throw BrandConflict()
        val clean = validate(data, snapshot.brand)
        val uploads = data.images.filterValues { it.isNotEmpty() }.mapValues { decode(it.value) }
        return replace(snapshot.id, uploads, data.images.keys) {
            val locked = access(caller, snapshot.id, true)
            if (locked.brand.revision != data.revision) throw BrandConflict()
            clean.copy(images = locked.brand.images)
        }.first
    }

    suspend fun legacyLogo(id: Int, bytes: ByteArray, mime: String): Association =
        replace(id, mapOf("logo" to (mime to bytes)), setOf("logo")) {
            Association.find { Associations.id eq id }.forUpdate().firstOrNull()?.brandFiles() ?: throw BrandMissing()
        }.second

    private suspend fun replace(
        id: Int, uploads: Map<String, Pair<String, ByteArray>>, changed: Set<String>, current: () -> ClubBrand
    ): Pair<Int, Association> {
        val fresh = uploads.mapValues { "a/$id/brand/" + UUID.randomUUID() }
        var previous = emptyList<String>()
        val result = try {
            for ((slot, image) in uploads) storage.store(image.second, fresh.getValue(slot), image.first)
            transaction(db) {
                val old = current()
                val club = Association.findById(id) ?: throw BrandMissing()
                previous = old.images.filterKeys { it in changed }.values.toList()
                val files = (old.images - changed) + fresh
                val next = old.copy(revision = old.revision + 1, images = files - "logo")
                club.picture = files["logo"]
                club.branding = next.storedBranding()
                club.brandEffect = next.effect
                club.brandEffectIntensity = next.effectIntensity
                next.revision to club
            }
        } catch (e: Exception) {
            discard(fresh.values.toList())
            throw e
        }
        discard(previous)
        return result
    }

    private suspend fun discard(files: List<String>) = withContext(NonCancellable) {
        if (files.isEmpty()) return@withContext
        try {
            storage.batchDelete(files)
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            LoggerFactory.getLogger(ClubBranding::class.java).warn("Club asset cleanup failed for {} images", files.size)
        }
    }
}
