package hollybike.api

import hollybike.api.base.IntegrationSpec
import hollybike.api.base.auth
import hollybike.api.services.group.GroupConflict
import hollybike.api.services.group.GroupDenied
import hollybike.api.services.seasonclub.*
import hollybike.api.stores.UserStore
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.matchers.shouldBe
import io.ktor.client.request.*
import io.ktor.http.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection

private fun clubOuting(): Int = transaction {
    val event = (connection.connection as Connection).createStatement().use { s ->
        s.executeQuery("""INSERT INTO events(name,association,status,owner,start_date_time,end_date_time,activity)
        VALUES ('Col des Prés',2,2,2,NOW()+INTERVAL '1 day',NOW()+INTERVAL '2 days','road') RETURNING id_event""")
            .use { r -> r.next(); r.getInt(1) }
    }
    exec("""INSERT INTO event_participations("user",event,role) VALUES (2,$event,2),(3,$event,1)""")
    event
}

class SeasonClubTest : IntegrationSpec({
    test("the coach gets the selected variant, only explicit durations, and distinct discoveries") {
        onPremiseTestApp {
            startApplication()
            val event = clubOuting()
            val store = SeasonClubStore(transaction { db }) { it }
            val easy = Option("Endurance", "road", 40,"Vélo","Lac")
            val plan = ClubChange("plan",event,0,"Grimper", listOf(easy,easy.copy(name="VTT",activity="mtb")))
            client.get("/api/season/club") { auth(UserStore.user2) }.status shouldBe HttpStatusCode.OK
            shouldThrow<GroupDenied> { store.view(3,plan) }
            store.view(2,plan)
            val chosen = store.view(3,ClubChange("choose",event,1,choice=0)).events.first { it.id==event }.session!!
            chosen.choice shouldBe 0
            chosen.members.size shouldBe 0
            fun seconds() = store.view(2).events.first { it.id==event }.session!!.members.single().seconds
            seconds() shouldBe null
            shouldThrow<GroupConflict> { store.view(2,plan.copy(revision=1)) }
            store.view(3, ClubChange("share",event,1,seconds=700))
            seconds() shouldBe 700
            store.view(3, ClubChange("share",event,1))
            seconds() shouldBe null
            val goal = store.view(2,ClubChange("challenge",title="Cols",target=20,activity="road")).challenges.first()
            val add = ClubChange("contribute",id=goal.id,label="Col des Prés")
            store.view(2,add)
            store.view(3,add.copy(label=" COL  des pres ")).challenges.first().progress shouldBe 1
            store.view(2).challenges.first().badge shouldBe true
            store.view(3).challenges.first().badge shouldBe true
        }
    }

    test("withdrawal and regrant invalidate the book and never add unselected credits") {
        onPremiseTestApp {
            startApplication()
            val event = clubOuting()
            transaction { exec("UPDATE events SET status=4 WHERE id_event=$event") }
            val store = SeasonClubStore(transaction { db }) { it }
            val key = store.view(3).assets.first { it.event==event && it.kind=="credit" && it.mine }.key
            val permit = ClubChange("consent",key=key,allowed=true)
            shouldThrow<GroupDenied> { store.view(2,permit) }
            store.view(3,permit)
            val edition = Edition("preview","<script>Club</script>", listOf(event),listOf(key))
            val proof = store.book(2,edition){null}.first
            proof.assets.single().key shouldBe key
            val export = edition.copy(action="export",revision=proof.revision)
            val html = store.book(2,export){null}.second!!.html
            html.contains("<script>") shouldBe false
            html.contains("&lt;script&gt;Club") shouldBe true
            store.view(3,permit.copy(allowed=false))
            store.book(2,edition){null}.first.missing shouldBe listOf(key)
            shouldThrow<GroupConflict> { store.book(2,export){null} }
            store.view(3,permit)
            shouldThrow<GroupConflict> { store.book(2,export){null} }
        }
    }
})
