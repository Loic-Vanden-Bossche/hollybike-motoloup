package hollybike.api

import hollybike.api.base.IntegrationSpec
import hollybike.api.base.auth
import hollybike.api.services.rider.Logbook
import hollybike.api.stores.UserStore
import hollybike.api.types.event.participation.TUserJourney
import hollybike.api.types.lists.TLists
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection

class JourneyHistoryApiTest : IntegrationSpec({
    test("profile search includes event, step and detached names with the same scope on every page") {
        onPremiseTestApp { client ->
            startApplication()
            val (linked, detached, unknown) = transaction {
                fun id(sql: String) = (connection.connection as Connection).createStatement().use { statement ->
                    statement.executeQuery(sql).use { it.next(); it.getInt(1) }
                }
                val event = id("""INSERT INTO events(name,association,status,owner,start_date_time)
                    VALUES ('Virée du lundi',2,4,2,NOW()) RETURNING id_event""")
                val destination = id("""INSERT INTO positions(latitude,longitude,place_type,city_name)
                    VALUES (45.701,5.91,'city','Aix-les-Bains') RETURNING id_position""")
                val route = id("""INSERT INTO journeys(name,creator,association,destination)
                    VALUES ('Col',2,2,$destination) RETURNING id_journey""")
                val step = id("""INSERT INTO event_journey_steps(event,journey,position,name)
                    VALUES ($event,$route,1,'Les crêtes') RETURNING id_event_journey_step""")
                val linked = id("""INSERT INTO users_journeys("user",journey,event,event_journey_step,total_distance)
                    VALUES (2,'test/linked',$event,$step,21000) RETURNING id_user_journey""")
                val detached = id("""INSERT INTO users_journeys("user",journey,name,total_distance)
                    VALUES (2,'test/detached','Virée d''été 100%_',21000) RETURNING id_user_journey""")
                val unknown = id("""INSERT INTO users_journeys("user",journey,name)
                    VALUES (2,'test/unknown','Virée 1000m') RETURNING id_user_journey""")
                exec("""INSERT INTO users_journeys("user",journey,name) VALUES (3,'test/other','Virée')""")
                Triple(linked, detached, unknown)
            }
            suspend fun page(q: String, index: Int = 0, viewer: Pair<Int, String> = UserStore.user1) =
                client.get("/api/user-journeys/user/2") {
                    auth(viewer)
                    parameter("query", q)
                    parameter("sort", "total_distance.desc")
                    parameter("per_page", 2)
                    parameter("page", index)
                }.body<TLists<TUserJourney>>()

            val first = page("VIREE", viewer = UserStore.user2)
            first.totalData shouldBe 3L
            first.totalPage shouldBe 2
            first.data.map { it.id } shouldBe listOf(detached, linked)
            page("virée", 1).data.map { it.id } shouldBe listOf(unknown)
            page("cretes lundi").data.single().stepName shouldBe "Les crêtes"
            page("100%_").data.single().id shouldBe detached
            page("d'ete").data.single().id shouldBe detached
            val otherClub = page("virée", viewer = UserStore.user3)
            otherClub.data.size shouldBe 0
            otherClub.totalData shouldBe 0L

            suspend fun book() = client.get("/api/rider?garage=2") {
                auth(UserStore.user1)
            }.body<Logbook>().records
            val initial = book()
            val event = initial.single { it.id == linked }.event!!
            initial.single { it.id == linked }.destination shouldBe "Aix-les-Bains"
            initial.single { it.id == detached }.destination shouldBe null
            transaction {
                exec("""INSERT INTO users_journeys("user",journey,event,name)
                    VALUES (2,'test/legacy',$event,'Ancien trajet')""")
            }
            book().single { it.title == "Ancien trajet" }.destination shouldBe "Aix-les-Bains"
            transaction {
                exec("""WITH added AS (
                    INSERT INTO journeys(name,creator,association) VALUES ('Retour',2,2) RETURNING id_journey
                ) INSERT INTO event_journey_steps(event,journey,position)
                    SELECT $event,id_journey,2 FROM added""")
            }
            val multiple = book()
            multiple.single { it.title == "Ancien trajet" }.destination shouldBe null
            multiple.single { it.id == linked }.destination shouldBe "Aix-les-Bains"

            transaction {
                exec("""INSERT INTO users_journeys("user", journey, event, name)
                    SELECT 2, 'test/old-club', id_event, 'Ancienne association'
                    FROM events WHERE association <> 2 ORDER BY id_event LIMIT 1""")
            }
            page("Ancienne association").totalData shouldBe 1L
            val visitor = page("Ancienne association", viewer = UserStore.user2)
            visitor.totalData shouldBe 0L
            visitor.data.isEmpty() shouldBe true
        }
    }
})
