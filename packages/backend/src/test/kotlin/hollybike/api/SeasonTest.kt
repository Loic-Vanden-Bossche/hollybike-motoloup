package hollybike.api

import hollybike.api.base.IntegrationSpec
import hollybike.api.base.auth
import hollybike.api.services.rider.PersonalRide
import hollybike.api.services.rider.PersonalRideConflict
import hollybike.api.services.season.*
import hollybike.api.stores.UserStore
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.client.statement.*
import io.ktor.http.*
import kotlinx.serialization.json.JsonPrimitive

class SeasonTest : IntegrationSpec({
    val start = 1761065600000L
    val plan = TrainingSession(0,"Endurance","road",start,"endurance",blocks=listOf(Block("Bloc","seconds",60,5)))
    val bike = "c:road:Alpes"
    val result = SessionResult(start,180,1200,false,bike=bike,
        laps=List(3) { Lap(0,it,"done",60,400) },
        samples=listOf(SeasonSample(0,0,heart=100),SeasonSample(90,600),SeasonSample(180,1200,heart=112)))
    val path = "/api/season"

    test("club session is attached only once, an incomplete result cannot be overwritten by moving its date") {
        val event = Outing(13,"Col", start+1000,"road")
        val item = plan.copy(event=event.id)
        val change = SeasonChange("session",session=item)
        val scheduled = SeasonPlan().schedule(change,listOf(event))
        scheduled.sessions.single().start shouldBe event.start
        shouldThrow<PersonalRideConflict> { scheduled.schedule(change,listOf(event)) }
        val completed = scheduled.copy(sessions=listOf(item.copy(id=1,result=result)))
        shouldThrow<PersonalRideConflict> {
            completed.schedule(change.copy(session=item.copy(id=1,start=start+2000)),listOf(event))
        }
        shouldThrow<IllegalArgumentException> { result.copy(indoor=true,
            samples=listOf(SeasonSample(1,lon=0.0,lat=0.0))).validate(plan) }
    }

    test("a private phone session keeps missing sensor values, retries once and merges one tracker file") {
        onPremiseTestApp { client ->
            val owner = UserStore.user1
            suspend fun edit(body: SeasonChange) = client.post(path) {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(body)
            }
            suspend fun HttpResponse.view(): SeasonView {
                status shouldBe HttpStatusCode.OK
                return body()
            }
            val initial = client.get(path) { auth(owner) }.view()
            val add = SeasonChange("session",initial.revision,session=plan)
            val booked = edit(add).view()
            edit(add).status shouldBe HttpStatusCode.Conflict
            val id = booked.sessions.single().id
            val finish = SeasonChange("finish",id=id,result=result)
            val sent = edit(finish).view()
            sent.sessions.single().result!!.laps.size shouldBe 3
            sent.sessions.single().result!!.samples.size shouldBe 0
            edit(finish).view() shouldBe sent
            val note = edit(SeasonChange("feeling",sent.revision,id,feeling="Privé")).view()
            val key = "t:$id"
            client.get("$path/record?key=$key") { auth(UserStore.user2) }.status shouldBe HttpStatusCode.NotFound
            client.get(path) { auth(UserStore.user2) }.view().sessions.size shouldBe 0
            client.get("$path/record?key=$key") { auth(owner) }.body<RecordDetail>().samples.map { it.heart } shouldBe listOf(100,null,112)
            val bytes = client.get("$path/export?key=$key") { auth(owner) }.body<ByteArray>()
            suspend fun upload(endpoint: String, data: ByteArray = bytes) = client.post("$path/$endpoint") {
                auth(owner)
                contentType(ContentType.Application.OctetStream)
                setBody(data)
            }
            upload("importPreview",bytes.copyOf(bytes.size-1)).status shouldBe HttpStatusCode.BadRequest
            upload("importPreview").body<FitPreview>().matches.map { it.key } shouldBe listOf(key)
            val endpoint = "import?revision=${note.revision}&replace=$key"
            val imported = upload(endpoint).view()
            imported.records.single { it.selected }.bike shouldBe bike
            imported.records.single { it.selected }.source shouldBe "fit"
            imported.sessions.single().feeling shouldBe "Privé"
            upload(endpoint).view() shouldBe imported
            upload("importPreview").body<FitPreview>().duplicate shouldBe true
        }
    }

    test("a wheel transferred twice and then retired follows the selected mount only") {
        val second = "c:road:Bleu"
        val bikes = listOf(SeasonBike(bike,"Alpes","road",false),SeasonBike(second,"Bleu","road",false))
        var state = SeasonPlan().parts(SeasonChange("part",name="Roue",kind="wheel",at=start,
            bike=JsonPrimitive(bike),limitHours=12),bikes)
        state = state.parts(SeasonChange("service",id=1,at=start,text="Pneu",invoice="F1"),bikes)
        state = state.parts(SeasonChange("move",id=1,at=start+10,from=bike,bike=JsonPrimitive(second)),bikes)
        state = state.parts(SeasonChange("move",id=1,at=start+20,from=second,bike=JsonPrimitive(bike)),bikes)
        state = state.parts(SeasonChange("retire",id=1,at=start+30),bikes)
        val record = SportRecord("a","R","road",start,20,110,bike=bike)
        val checked = state.components.single().count(listOf(record,record.copy(start=start+10),
            record.copy(start=start+10,bike=second),record.copy(start=start+20),
            record.copy(start=start+25,selected=false),record.copy(start=start+30)))
        checked.meters shouldBe 330L
        checked.seconds shouldBe 60L
        checked.services.single().invoice shouldBe "F1"
    }

    test("only measured and closed refill intervals give a consumption") {
        val moto = SeasonBike("m:7","Moto","moto",false,capacity=15.0)
        val partials = List(2) { Reading(it,moto.key,start+it,100.0+it*100,850,5.0) }
        moto.observed(partials,emptyList()).rate shouldBe null
        moto.observed(partials,emptyList()).spent shouldBe 1700L
        val tank = listOf(partials[0].copy(full=true,forecast=220.0),partials[1],partials[1].copy(at=start+2,odometer=300.0,full=true))
        val observed = moto.observed(tank,emptyList())
        observed.rate shouldBe 5.0
        observed.range shouldBe 300.0
        observed.delta shouldBe -20.0
        val electric = SeasonBike(bike,"Alpes","road",true,capacity=500.0)
        val recharge = Reading(1,bike,start,0.0,44,null,before=20,after=80)
        val next = recharge.copy(id=2,at=start+1,odometer=30.0)
        electric.observed(listOf(recharge,next),emptyList()).rate shouldBe null
        electric.observed(listOf(recharge,next.copy(amount=300.0)),emptyList()).rate shouldBe 10.0
    }

    test("phone pauses do not join GPS fixes or add distance") {
        val fixes = List(4) { i -> listOf(start+i*10000L,600000L+i*100,4500000L,3000L,10L,105L) }
        val trace = PersonalRide("Lacs","free",null,200,30,5,null,listOf(2),fixes,"road").trace()
        trace.size shouldBe 5
        trace[2].lon shouldBe null
        trace[1].meters shouldBe trace[3].meters
    }

    test("align only common portions, drop missing power and exclude indoor mileage") {
        val record = SportRecord("a","Alpes","road",start,100,1000,bike=bike)
        val samples = List(21) { i -> SeasonSample(i*5,i*50,6.0,45+i*.00045,400.0+i,
            power=if(i%2==0)null else 200) }
        val a = RecordDetail(record,samples)
        val b = RecordDetail(record.copy(key="b",electric=true),samples.take(11))
        val result = comparePassages(a,b,0,1000)
        result.sections.first().second!!.power shouldBe 200
        result.common shouldBe 500
        val paused = b.copy(samples=b.samples.toMutableList().apply { add(2,SeasonSample(10)) })
        comparePassages(a,paused,0,1000).common shouldBe 250
        result.sections.last().second shouldBe null
        shouldThrow<IllegalArgumentException> { comparePassages(a,b.copy(record=b.record.copy(indoor=true)),0,1000) }
    }
})
