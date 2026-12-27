// Adapt the club campaign to the Preact client. No remote API, authentication or delivery.
import http from 'node:http'
import {execFileSync} from 'node:child_process'
import {readFileSync, writeFileSync, existsSync, statSync, createReadStream, mkdirSync} from 'node:fs'
import {resolve, extname} from 'node:path'
import {fileURLToPath} from 'node:url'

const root=fileURLToPath(new URL('../../../',import.meta.url))
const dist=resolve(root,'marketing/output/presentation-client/web-client')
const media=resolve(root,'marketing/output/club/20261227-022140-cartes')
const followup=process.argv.includes('--extras')
const extraScenes=followup||process.argv.includes('--complement')
const out=resolve(root,'marketing/output/presentation-client/raw',extraScenes?'complement':'web')
mkdirSync(out,{recursive:true})
const audit=JSON.parse(readFileSync(resolve(root,'marketing/presentation/web',extraScenes?'complement.json':'audit.json'),'utf8'))
if(extraScenes)audit.push(...JSON.parse(readFileSync(resolve(root,'marketing/presentation/web/audit.json'),'utf8')))
const {rows,logo,brand,previews,now:clock}=JSON.parse(readFileSync(resolve(media,'campaign.json'),'utf8'))
const now=Date.parse(clock), day=86400000
const table=name=>rows.filter(([t])=>t===name).map(([,row,key],i)=>({...row,key,id:i+1}))
const key=r=>r?.$ref
const url=file=>file?'/media/'+file:undefined
const find=(items,r)=>items.find(i=>i.key===key(r))
const byId=(items,id)=>items.find(i=>i.id===Number(id))
const lookup=(items,r)=>find(items,r)?.id
const mediaBrand={...brand,images:Object.fromEntries(Object.entries({...brand.images,logo}).map(([k,v])=>[k,url(v)]))}
const club={name:'HollyBike',id:1,status:'Enabled',picture:url(logo),brand:mediaBrand}
const users=table('users').map(({id,username,role,last_login,profile_picture,key})=>({
 id,key,username,role,last_login,profile_picture:url(profile_picture),association:club,status:'Enabled',scope:id===7?'Admin':'User',
 email:username.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'').replaceAll(' ','.')+'@club.example'
}))
// The original campaign links its presenter by reference only. Use its fictional president instead.
const self={...users[6],id:37,key:'u0'}
Object.assign(users[6],{username:'Lise Marchal',role:'Bénévole',email:'lise.marchal@club.example',profile_picture:url(brand.images.darkLogo),scope:'User'})
users.unshift(self)
const person=r=>find(users,r)
const positions=table('positions')
const journeys=table('journeys').map(j=>({
 ...j,association:club,creator:person(j.creator),start:find(positions,j.start),end:find(positions,j.end),destination:find(positions,j.destination),
 file:url(j.file),preview_image:url(previews[j.key]?.[0]),preview_image_light:url(previews[j.key]?.[1]),totalDistance:j.total_distance,
 minElevation:j.min_elevation,maxElevation:j.max_elevation,totalElevationGain:j.total_elevation_gain,totalElevationLoss:j.total_elevation_loss
}))
journeys.sort((a,b)=>Number(b.key==='route-galibier')-Number(a.key==='route-galibier'))
const events=table('events').map(e=>({...e,owner:person(e.owner),association:club,status:e.key==='live'?'Now':['','Pending','Scheduled','Cancelled','Finished'][e.status],image:url(e.image)}))
const steps=table('event_journey_steps').map(s=>({...s,event:lookup(events,s.event),journey_id:lookup(journeys,s.journey),journey:find(journeys,s.journey),pauses:s.pause_minutes?.split(',').map(Number)}))
const tracks=table('users_journeys').map(t=>({...t,user:person(t.user),event:lookup(events,t.event),file:url(t.journey),step:lookup(steps,t.event_journey_step)}))
const photos=table('event_images').map(i=>({...i,url:url(i.path),event:lookup(events,i.event),owner:person(i.owner),position:find(positions,i.position)}))
const participations=table('event_participations').map(m=>{
 const user=person(m.user),event=lookup(events,m.event)
 const journeys=tracks.filter(t=>t.user?.id===user?.id&&t.event===event).map(t=>({stepId:t.step,journey:{id:t.id,file:t.file}}))
 return {id:m.id,key:m.key,user,event,userId:user?.id,role:m.role===2?'Organizer':'Member',joinedDateTime:m.joined_date_time,isImagesPublic:m.is_images_public,stepJourneys:journeys}
})
const rides=table('event_ride_members')
const groups=participations.map(m=>{
 const row=rides.find(r=>key(r.participation)===m.key)
 return {...row,event:m.event,id:m.userId,name:m.user?.username,organizer:m.role==='Organizer',pilot:find(participations,row?.pilot)?.userId,reported:Date.parse(row?.reported)||undefined,arrival:Date.parse(row?.arrival)||undefined}
})
const money=table('expenses').map(e=>({...e,proof:url(e.proof),event:lookup(events,e.event),split:e.split&&{...e.split,payer:person(e.split.payer)?.id,shares:e.split.shares?.map(s=>({...s,user:person(s.user)?.id}))}}))
const invitations=[{id:1,label:'Printemps dans les Alpes',role:'User',association:club,creation:new Date(now-8*day),expiration:new Date(now+91*day),max_uses:15,uses:8,status:'Enabled',link:'https://club.example/invite?club=alpes'}]
const reports=table('moderation_reports').map(r=>({...r,target:lookup(photos,r.target),preview:find(photos,r.target)?.url}))
invitations.push({id:3,label:'Rassemblement d’automne',role:'User',association:club,creation:new Date(now-65*day),expiration:new Date(now-35*day),max_uses:10,uses:6,status:'Expired'})
const places=table('club_places')
const messages=table('club_place_posts')
const entry=item=>({id:item.id,name:item.name,category:item.category,address:item.address,hours:item.hours,point:[item.lon,item.lat],primary:item.is_primary,verified:Date.parse(item.verified_at)||undefined,cover:messages.find(m=>key(m.place)===item.key&&m.is_cover)?.id})
const waits=table('event_waitlist').map(w=>({...w,name:person(w.member).username,event:lookup(events,w.event)}))
const polls=table('ride_polls').map(p=>({...p,open:!p.final_tally,author:person(p.author).username,manager:key(p.author)==='u0',event:lookup(events,p.event),votes:table('ride_poll_answers').filter(a=>key(a.poll)===p.key)}))
function poll(p){
 const scores=Array.from({length:p.question.slots.length*p.question.rides.length},(_,id)=>{
  const voters=p.votes.filter(v=>v.answer.picks.includes(id))
  return {id,members:voters.length,guests:voters.filter(v=>v.answer.passenger).length}
 })
 const mine=p.votes.find(v=>key(v.member)==='u0')?.answer
 return {...p,title:p.question.title,dates:p.question.slots.length,rides:p.question.rides.length,answered:!!mine,mine,converted:!!p.event,now,tally:p.final_tally||{scores,responses:p.votes.length},recommended:scores.sort((a,b)=>b.members-a.members)[0]?.id}
}
const bikes=table('rider_bikes').filter(b=>key(b.owner)==='u0')
const service=table('rider_maintenance')
for(const row of service){const bike=find(bikes,row.bike);if(bike&&row.entry.km<0){row.entry.km+=bike.odometer_km;if(row.invoice_type==='pdf')row.invoice.$binary=execFileSync('python3',['-B',resolve(root,'marketing/presentation/web/invoice.py')],{input:JSON.stringify({...row.entry,bike:bike.brand+' '+bike.model})}).toString().trim()}}
const records=tracks.filter(t=>t.user?.id===self.id).map(t=>({date:Date.parse(t.created_at),id:t.id,event:t.event,title:t.name,meters:t.total_distance,bike:lookup(bikes,t.rider_bike)})).sort((a,b)=>b.date-a.date)
const companions=new Set(groups.filter(g=>g.id!==self.id&&records.some(r=>r.event===g.event)).map(g=>g.id)).size
const inbox=[
 ['changes','duo','Le lac à deux','Lou Besson a précisé le lieu de départ.'],
 ['registration','queue','Une place se libère','Confirmez votre participation au relais des vignes.'],
 ['day','cafe','Le café des nouveaux','Retrouvez les participants demain matin.'],
 ['recap','lights','Bilans et souvenirs','Les photos et les parcours du groupe sont disponibles.'],
 ['club','trip','Les trois vallées en itinérance','Le programme des trois journées est disponible.']
].map(([category,slug,title,body],i)=>{
 const e=events.find(e=>e.key===slug)
 return {id:10-i,created:now-(i+1)*3600000,seen:i>2,notice:{category,title,body,event:e.id,departure:Date.parse(e.start_date_time)}}
})
let settings={enabled:true,muted:[],quiet:false,discreet:true,from:1320,until:480,zone:'Europe/Paris'}
// The road-condition drill compares the two recorded lakeshore routes.
const route=name=>JSON.parse(readFileSync(resolve(media,'media','galibier-20261227-022140/roadbooks',name+'.geojson'),'utf8'))
const west=route('duingt'),east=route('lac'),galibier=route('galibier')
const planWest=west.properties.roadbook
planWest.doc.stops.splice(1,1)
planWest.sections=[{end:west.geometry.coordinates.length-1,meters:20774,seconds:1676}]
const pumps=[
 [54,'Carrefour Market','Le Bourg-d’Oisans','Route de Grenoble',1.879,245,80],
 [209,'TotalEnergies','Le Bourg-d’Oisans','Route des Alpes',1.926,322,112],
 [600,'Élan','Le Freney-d’Oisans','Route nationale',1.899,138,76],
 [1450,'AVIA','La Grave','Route du Lautaret',1.952,172,80],
 [3995,'Esso','Valloire','Avenue de la Vallée d’Or',1.923,175,79],
]
const trackPath=galibier.geometry.coordinates
const nearest=pt=>trackPath.reduce((n,p,i)=>Math.hypot(p[0]-pt[0],p[1]-pt[1])<Math.hypot(trackPath[n][0]-pt[0],trackPath[n][1]-pt[1])?i:n,0)
const lengths=[0]
for(let i=1;i<trackPath.length;i++){
 const a=trackPath[i-1],z=trackPath[i]
 lengths.push(lengths.at(-1)+111195*Math.hypot((a[0]-z[0])*.706,a[1]-z[1]))
}
let state={},branch
const slugs=Object.fromEntries([...events,...journeys,...polls,...tracks.filter(t=>t.user?.id===self.id)].map(e=>[e.key,e.id]))
const onboarding={update_default_user:true,update_association:true,create_invitation:true}
const insights={
 events_by_month:Object.values(events.reduce((acc,e)=>{
   const [year,month]=e.start_date_time.split('-').map(Number),status=e.status.toLowerCase(),k=[year,month,status].join('-')
   acc[k]??={year,month,status,count:0};acc[k].count++;return acc
 },{})),invitation_funnel:{total_created:7,active_links:3,used_links:6,expired_links:3,disabled_links:1,saturated_links:2},
 journey_adoption:{total_events:events.length,total_events_with_journey:events.filter(e=>steps.some(s=>s.event===e.id)).length,total_journeys:journeys.length,adoption_rate_percent:98},
 users_by_status:[{key:'enabled',count:users.length}],user_last_login_buckets:[{key:'0_7_days',count:24},{key:'8_30_days',count:13}]
}
function response(path,q,b,method,res){
 const post=method!=='GET'
 function list(items){
  const page=Number(q.get('page')||0),per_page=Number(q.get('per_page')||10),query=(q.get('query')||'').toLowerCase()
  let rows=items.filter(o=>!query||[o.name,o.username,o.label,o.email,o.user?.username].join(' ').toLowerCase().includes(query))
  const [sort,dir]=q.get('sort')?.split('.')||[]
  if(sort)rows.sort((a,b)=>String(a[sort]).localeCompare(String(b[sort]))*(dir==='desc'?-1:1))
  return {page,per_page,total_page:Math.ceil(rows.length/per_page),total_data:rows.length,data:rows.slice(page*per_page,(page+1)*per_page)}
 }
 const [base,id,sub,extra,more]=path.split('/')
 if(path.endsWith('/meta-data'))return {name:true,status:true,username:true,role:true,creation:true,start_date_time:true,email:true}
 if(path==='conf-done')return {conf_done:true}
 if(path==='on-premise')return {is_on_premise:state.setup==='1'}
 if(path==='conf')return {db:{url:'jdbc:postgresql://db.club.example/hollybike'},security:{audience:'club',domain:'club.example',realm:'HollyBike'},smtp:{url:'mail.club.example',port:587,sender:'club@club.example'},storage:{localPath:'/photos'}}
 if(base==='auth')return {token:'simulation',refresh_token:'simulation',deviceId:'film'}
 if(base==='users'){
  if(!id)return list(users)
  const target=id==='me'?self:byId(users,id)
  if(extraScenes&&method==='DELETE'&&target&&target!==self){
   users.splice(users.indexOf(target),1)
   res.statusCode=204
   return {}
  }
  if(post&&target)for(const k of ['username','role','scope','status','email'])if(b[k])target[k]=b[k]
  return target||{}
 }
 if(path==='associations/me/insights')return insights
 if(sub==='onboarding')return Object.assign(onboarding,b)
 if(base==='invitation'||sub==='invitations'){
  if(post&&!id)invitations.unshift({...invitations[0],...b,id:2,max_uses:b.maxUses,association:club,creation:new Date(now),uses:0})
  if(sub==='disable')invitations.splice(invitations.findIndex(i=>i.id===+id),1)
  return post?invitations[0]:list(invitations)
 }
 if(base==='associations'){
  if(!id&&post){res.statusCode=201;branch={id:2,name:b.name,status:'Enabled',brand:{images:{}}};return branch}
  if(!id)return list(branch?[club,branch]:[club])
  if(+id===2&&branch){
   if(sub==='data')return {total_user:0,total_event:0,total_event_with_journey:0,total_journey:0}
   if(sub==='branding')return {...branch,editable:true,revision:1}
   if(post&&!sub)for(const k of ['name','status'])if(b[k])branch[k]=b[k]
   return branch
  }
  if(post&&!sub)for(const k of ['name','status'])if(b[k])club[k]=b[k]
  if(sub==='data')return {total_user:users.length,total_event:events.length,total_event_with_journey:insights.journey_adoption.total_events_with_journey,total_journey:journeys.length}
  if(sub==='branding'){
   if(post){const images={...club.brand.images,...b.images};Object.assign(club.brand,b,{images});return {revision:2}}
   const images=Object.fromEntries(Object.entries({...brand.images,logo}).map(([k,file])=>[k,'data:image/'+(file.endsWith('.png')?'png':'jpeg')+';base64,'+readFileSync(resolve(media,'media',file)).toString('base64')]))
   return {...club,brand:{...club.brand,images},editable:true,revision:1}
  }
  return club
 }
 if(base==='places'){
   if(id==='locations')return {canManage:true,locations:places.filter(p=>p.category==='club').map(entry)}
   if(!id&&!post)return places.filter(p=>p.category!=='club'&&p.id>+(q.get('after')||0)).map(entry)
   if(extraScenes&&post&&b.action==='create'&&b.place){
    b.id=places.length+1
    const location={...b.place,id:b.id,key:'local'+b.id,lon:b.place.point[0],lat:b.place.point[1],author:{$ref:'u0'},revision:0,is_primary:false}
    places.push(location)
   }
   const spot=byId(places,id||b.id)
   if(!spot)return {}
   if(post){
    if(b.action==='verify'){spot.verified_at=new Date();spot.verifier={$ref:'u0'}}
    if(extraScenes&&b.action==='primary')for(const location of places)if(location.category==='club')location.is_primary=location.id===spot.id
    if((b.action==='post'&&b.comment)||(extraScenes&&b.photo)){
     const first=!messages.some(m=>key(m.place)===spot.key&&m.photo)
     messages.unshift({id:messages.length+1,place:{$ref:spot.key},author:{$ref:'u0'},comment:b.comment,created:new Date(),photo:b.photo?{$binary:b.photo}:null,is_cover:!!b.photo&&first})
    }
    if(b.name)for(const k of ['name','address','hours','note'])if(b[k])spot[k]=b[k]
    spot.revision++
   }
   const posts=messages.filter(m=>key(m.place)===spot.key).map(m=>({id:m.id,photo:!!m.photo,author:person(m.author)?.username,removable:true,comment:m.comment,created:Date.parse(m.created)}))
   return {item:entry(spot),editable:true,author:person(spot.author)?.username,revision:spot.revision,note:spot.note,verifier:person(spot.verifier)?.username,posts}
 }
 if(base==='reports'){if(post){reports.splice(0,1);res.statusCode=204};return reports}
 if(base==='notifications'){
  if(b.action==='settings')settings=b.settings
  for(const n of inbox)if(b.action==='all'||b.id===n.id)n.seen=b.action!=='unread'
  return {items:inbox.filter(n=>!n.seen||q.get('unread')!=='true'),event:byId(inbox,b.id)?.notice.event,settings,unread:inbox.filter(n=>!n.seen).length,through:10,push:true,weatherAlerts:true}
 }
 if(base==='ride-polls'){
  if(!id&&post){const p={question:b,title:b.title,author:self.username,manager:true,open:true,votes:[],revision:1,id:polls.length+1};polls.push(p);return poll(p)}
  if(!id)return polls.map(poll)
  const p=byId(polls,id)
  if(post){
   p.revision++
   if(b.action==='close')p.open=false
   if(b.action==='vote'||b.action==='withdraw'){
    p.votes=p.votes.filter(v=>key(v.member)!=='u0')
    if(b.answer)p.votes.push({member:{$ref:'u0'},answer:b.answer})
   }
   if(b.action==='draft'){
    const slot=p.question.slots[b.selected%p.question.slots.length]
    const ride=p.question.rides[Math.floor(b.selected/p.question.slots.length)]
    p.event=events.length+1;p.open=false;p.selected=b.selected
    events.push({...byId(events,slugs.draft),id:p.event,name:ride.destination,description:p.question.note,start_date_time:new Date(slot.start),end_date_time:new Date(slot.finish),owner:self,image:club.brand.images.eventCover})
    participations.push({user:self,userId:self.id,event:p.event,role:'Organizer',isImagesPublic:true,joinedDateTime:new Date(now)})
   }
  }
  return poll(p)
 }
 if(base==='rider'){
  if(id==='outlines')return q.get('ids').split(',').map(i=>({...byId(tracks,i).rider_outline,id:+i}))
  if(id==='maintenance'){
   const bike=byId(bikes,sub)
   if(extra==='invoice'){const s=byId(service,more);return {type:s.invoice_type,data:s.invoice.$binary}}
   if(b.action==='counter'){bike.odometer_km=b.reading;bike.maintenance_revision++}
   if(b.action==='save')service.unshift({id:900,bike:{$ref:bike.key},entry:b.entry})
   return {owner:self.id,book:{name:bike.brand+' '+bike.model,revision:bike.maintenance_revision,reading:bike.odometer_km,measured:Date.parse(bike.odometer_at),meters:records.filter(r=>r.bike===bike.id).reduce((n,r)=>n+r.meters,0),rows:service.filter(s=>key(s.bike)===bike.key).map(s=>({...s,invoice:s.invoice_type}))}}
  }
  if(b.action==='save'&&b.bike)Object.assign(byId(bikes,b.bike),{model:b.spec.model,brand:b.spec.brand,consumption_dl:b.spec.consumptionDl})
  if(b.action==='save'&&b.bike&&b.photo)byId(bikes,b.bike).photo={$binary:b.photo}
  if(b.action==='select')for(const bike of bikes)bike.active=bike.id===b.bike
  if(b.action==='assign')byId(records,b.journey).bike=b.bike
  if(b.action==='archive'||b.action==='restore')byId(bikes,b.bike).archived=b.action==='archive'
  return {owner:self.id,companions,bikes:bikes.map(b=>({id:b.id,active:b.active,archived:b.archived,services:service.filter(s=>key(s.bike)===b.key).length,photo:b.photo?.$binary,spec:{brand:b.brand,model:b.model,cc:b.engine_cc,year:b.model_year,tankDl:b.tank_dl,consumptionDl:b.consumption_dl,fuel:b.fuel}})),records}
 }
 if(path==='roadbooks/conditions'){
  const published=Math.floor(Date.now()/1000)-300
  return {published,notices:[{kind:'works',points:[west.geometry.coordinates[525]],start:published-3600,end:published+36000,place:'Rive ouest du lac d’Annecy',details:'Travaux sur chaussée · Bulletin de démonstration',updated:published}]}
 }
 if(path==='roadbooks/leg'){
  if(b.avoid?.length&&b.start[0]===west.geometry.coordinates[0][0])return {shape:east.geometry.coordinates.slice().reverse(),meters:21564,seconds:1739}
  const a=nearest(b.start),z=nearest(b.end)
  const meters=Math.round(Math.abs(lengths[z]-lengths[a]))
  return {shape:trackPath.slice(a,z+1),meters,seconds:Math.round(meters/11)}
 }
 if(path==='fuel/stations')return {fetchedAt:Date.now(),stations:pumps.map(([i,brand,ville,adresse,price],j)=>({
  id:j+1,brand,ville,adresse,card:true,highway:false,point:galibier.geometry.coordinates[i],
  fuels:Object.fromEntries(['SP98','E10','SP95'].map((k,n)=>[k,{price:price-[0,.076,.042][n],updated:Date.now()-7200000}]))}))}
 if(path==='fuel/route'){
  const [i,,,,,extraMeters,extraSeconds]=pumps[b.stationId-1]
  const points=galibier.geometry.coordinates,a=nearest(b.start),z=b.end?nearest(b.end):i
  const meters=Math.round(lengths[z]-lengths[a]+extraMeters)
  return {meters,shape:points.slice(a,z+1),extraMeters,extraSeconds,seconds:Math.round(meters/11)+extraSeconds,toPumpMeters:Math.round(lengths[i]-lengths[a]+extraMeters/2)}
 }
 if(base==='journeys'){
  if(+id===slugs['route-duingt']&&state.west)return {...byId(journeys,id),file:'/film/west.geojson'}
  if(!id&&post){res.statusCode=201;const j={...byId(journeys,slugs['route-galibier']),id:journeys.length+1,name:b.name,creator:self,created_at:new Date(now)};journeys.unshift(j);return j}
  if(method==='DELETE')journeys.splice(journeys.indexOf(byId(journeys,id)),1)
  return id?byId(journeys,id):list(journeys)
 }
 if(base==='expenses'&&post){
  const expense=id?byId(money,id):{id:Math.max(...money.map(m=>m.id))+1}
  if(!id)money.unshift(expense)
  if(sub==='proof')expense.proof=url('galibier-20261227-022140/receipts/HB-017-03.jpg')
  return Object.assign(expense,b)
 }
 if(base==='user-journeys'){
  if(id==='user')return list(tracks.filter(t=>t.user?.id===+sub))
  const t=byId(tracks,id)
  if(sub==='debrief')return tracks.filter(r=>r.step===t.step).map(r=>({id:r.id,name:r.user.username,mine:r.user.id===self.id,distance:r.total_distance,seconds:r.total_time,gain:r.total_elevation_gain,summit:r.max_elevation,road:r.road_profile}))
  return t
 }
 if(base==='events'){
  if(id==='images'){
   if(method==='DELETE'&&+sub){const photo=byId(photos,sub);if(photo)photos.splice(photos.indexOf(photo),1);res.statusCode=204;return {}}
   const images=photos.filter(i=>i.event===Number(q.get('id_event')?.split(':')[1])&&(sub!=='me'||i.owner.id===self.id))
   return list(images)
  }
  if(id==='participating')return list(state.next==='suggest'?[]:[byId(events,slugs[state.next||'sommet'])])
  if(id==='future')return list(state.next==='galibier'?[]:events.filter(e=>e.status==='Scheduled'))
  if(!id){
   if(post){
    res.statusCode=201
    const event={...byId(events,slugs.draft),id:events.length+1,name:b.name,description:b.description,start_date_time:b.start_date,end_date_time:b.end_date,owner:self,image:club.brand.images.eventCover}
    events.unshift(event)
    participations.push({user:self,userId:self.id,event:event.id,role:'Organizer',isImagesPublic:true,joinedDateTime:new Date(now)})
    if(b.reuseRoute)steps.push(...steps.filter(s=>s.event===b.reuseRoute).map((s,i)=>({...s,id:steps.length+1+i,event:event.id})))
    return event
   }
   return list([...events].sort((a,b)=>Math.abs(+new Date(a.start_date_time)-now)-Math.abs(+new Date(b.start_date_time)-now)))
  }
  const e=byId(events,id),belongs=r=>r.event===e.id
  const parts=participations.filter(belongs),mine=parts.find(p=>p.userId===self.id),plan=steps.filter(belongs),active=plan.find(s=>s.is_current)
  const images=photos.filter(belongs),recordings=tracks.filter(belongs),members=groups.filter(belongs),expenses=money.filter(belongs)
  if(!sub){
   if(post){for(const k of ['name','description','budget'])if(b[k]!=null)e[k]=b[k];if(b.publish)e.status='Scheduled';if(b.start_date)e.start_date_time=b.start_date;if(b.end_date)e.end_date_time=b.end_date;for(const s of plan)if(b.pauses?.[s.id])s.pauses=b.pauses[s.id]}
   return e
  }
  if(['schedule','cancel','finish','pend'].includes(sub)){e.status={schedule:'Scheduled',cancel:'Cancelled',finish:'Finished',pend:'Pending'}[sub];return e}
  if(sub==='details')return {event:e,callerParticipation:mine,journey_steps:plan,current_step_id:active?.id,current_journey:active?.journey,previewParticipants:parts.slice(0,5),previewParticipantsCount:parts.length,expenses}
  if(sub==='summary')return {participants:parts.length,completedRiders:new Set(recordings.map(t=>t.user.id)).size,openRecordings:0,steps:plan.length,plannedMeters:plan.reduce((s,j)=>s+j.journey.totalDistance,0),elevationGainMeters:plan.reduce((s,j)=>s+j.journey.totalElevationGain,0),recordedMeters:recordings.reduce((n,r)=>n+r.total_distance,0),recordedSeconds:recordings.reduce((n,r)=>n+r.total_time,0),photos:images.length,finances:{budget:e.budget,spent:expenses.reduce((n,r)=>n+r.amount,0)}}
  if(sub==='journey-steps'){
   if(b.journey_id)steps.push({id:steps.length+1,journey_id:b.journey_id,journey:byId(journeys,b.journey_id),name:b.name,position:plan.length+1,event:e.id,is_current:!plan.length})
   if(extra&&b.name)byId(steps,extra).name=b.name
   if(more==='current')plan.forEach(s=>s.is_current=s.id===+extra)
   if(method==='DELETE')steps.splice(steps.indexOf(byId(steps,extra)),1)
   return plan
  }
  if(sub==='participations'){
   if(method==='POST'&&!extra&&q.get('offer')){const i=waits.findIndex(r=>r.event===e.id&&key(r.member)==='u0');if(i>=0)waits.splice(i,1)}
   if(extra==='images-visibility')mine.isImagesPublic=b.is_images_public
   if(extra==='add-users')for(const userId of b.userIds){
    const user=byId(users,userId)
    participations.push({event:e.id,user,userId,role:'Member',joinedDateTime:new Date(now),isImagesPublic:true})
    if(followup)groups.push({event:e.id,id:userId,name:user.username,duty:'rider',pace:'steady'})
   }
   if(extra&&method==='DELETE'&&+extra){const p=parts.find(p=>p.userId===+extra);if(p)participations.splice(participations.indexOf(p),1)
    const row=members.find(m=>m.id===+extra)
    if(followup&&row)groups.splice(groups.indexOf(row),1)
   }
   if(extra==='candidates')return list(users.filter(u=>!parts.some(p=>p.userId===u.id)))
   if(!extra&&method==='POST'&&!mine&&q.get('pilot'))groups.push({event:e.id,id:self.id,name:self.username,pilot:+q.get('pilot'),duty:'passenger',pace:members[0]?.pace})
   if(!extra&&method==='POST'&&!mine)participations.push({event:e.id,user:self,userId:self.id,role:'Member',joinedDateTime:new Date(now),isImagesPublic:true})
   if(!extra&&method==='DELETE'&&mine)participations.splice(participations.indexOf(mine),1)
   if(more==='promote'||more==='demote')parts.find(p=>p.userId===+extra).role=more==='promote'?'Organizer':'Member'
   return list(parts)
  }
  if(sub==='group'){
   const member=byId(members,b.target||self.id)
   if(member&&b.action==='assign'&&b.replace)byId(members,b.replace).duty='rider'
   if(member&&b.action==='assign')Object.assign(member,{pace:b.pace,duty:b.duty,pilot:b.pilot})
   if(member&&b.action==='signal')Object.assign(member,{signal:b.value,reported:Date.now()})
   if(member&&b.action==='attendance')member.attendance=b.value
   return {self:self.id,phase:e.status,members}
  }
  if(sub==='waitlist'){
   if(e.key==='open1'&&members.length)members[0].seat_open=true
   if(state.offer&&e.key==='full'){const m=waits.find(r=>r.event===e.id&&key(r.member)==='u0');if(m)m.deadline=now+3600000}
   if(b.action==='limits')Object.assign(e,{people_limit:b.people,bike_limit:b.bikes,offer_minutes:b.minutes})
   if(b.action==='seat')byId(members,self.id).seat_open=b.open
   if(b.action==='queue'&&!waits.some(r=>r.event===e.id&&key(r.member)==='u0'))waits.push({id:900,name:self.username,event:e.id,member:{$ref:'u0'}})
   if(b.action==='withdraw'||b.action==='remove')waits.splice(waits.indexOf(byId(waits,b.request)),1)
   if(b.action==='first')waits.filter(belongs).forEach(w=>w.priority=w.id===b.request)
   const queue=waits.filter(belongs).sort((a,b)=>Number(b.priority)-Number(a.priority)).map((r,i)=>({...r,position:i+1}))
   return {manager:mine?.role==='Organizer',joined:!!mine,canOfferSeat:true,seatOpen:members.find(m=>m.id===self.id)?.seat_open,pilots:Object.fromEntries(members.filter(m=>m.seat_open).map(m=>[m.id,m.name])),mine:queue.find(w=>key(w.member)==='u0'),now,registered:parts.length,motorcycles:parts.length-members.filter(m=>m.pilot).length,held:0,heldBikes:0,waiting:queue.length,people:e.people_limit,bikes:e.bike_limit,minutes:e.offer_minutes,start:Date.parse(e.start_date_time),version:1,queue}
  }
  if(sub==='trip'){
   const trip=table('event_trips').find(t=>t.event.$ref===e.key)
   return {manager:true,revision:1,members:Object.fromEntries(parts.map(p=>[p.id,p.user.username])),days:(trip?.days||[]).map(d=>({...d,steps:d.steps?.map(s=>lookup(steps,s)),rooms:d.rooms?.map(r=>({...r,guests:r.guests.map(g=>String(lookup(participations,g.$concat[0])))}))}))}
  }
  if(sub==='film')return {title:e.name,start:Date.parse(e.start_date_time),cover:e.image,participants:parts.length,routes:plan.map(s=>s.journey.file),stages:plan.map(s=>s.name),photos:images.slice(0,10).map(i=>({url:i.url,lon:i.position?.longitude,lat:i.position?.latitude,owner:parts.findIndex(p=>p.userId===i.owner.id)})),tracks:recordings.map(r=>r.file),trackOwners:recordings.map(r=>parts.findIndex(p=>p.userId===r.user.id)),credits:parts.map(p=>p.user.username),avatars:parts.map(p=>p.user.profile_picture),revision:'campagne'}
  if(sub==='expenses'&&extra==='balance'){
   const members=parts.map(p=>({id:p.userId,name:p.user.username,active:true}))
   const entries=members.map(m=>({...m,paid:expenses.reduce((n,x)=>n+(x.split?.payer===m.id?x.amount:0),0),share:expenses.reduce((n,x)=>n+(x.split?.shares?.find(s=>s.user===m.id)?.amount||0),0)}))
   const transfers=[],dues=entries.map(e=>({...e,due:e.share-e.paid}))
   for(const a of dues)for(const c of dues)if(a.due>0&&c.due<0){const amount=Math.min(a.due,-c.due);transfers.push({from:a.id,to:c.id,amount});a.due-=amount;c.due+=amount}
   const mine=byId(entries,self.id)
   return {me:self.id,manager:true,members,transfers,entries,paid:mine?.paid||0,share:mine?.share||0}
  }
 }
 if(!['smtp-status','smtp','conf'].includes(base))console.warn('Missing',method,path)
 return {}
}
const files={'.css':'text/css','.html':'text/html','.js':'text/javascript','.jpeg':'image/jpeg','.jpg':'image/jpeg','.png':'image/png','.woff2':'font/woff2','.svg':'image/svg+xml','.json':'application/json','.geojson':'application/geo+json','.webp':'image/webp'}
const captures=new Map()
const indexFile=resolve(out,followup?'extras.json':'index.json')
const index=existsSync(indexFile)?JSON.parse(readFileSync(indexFile)):[]
http.createServer(async(req,res)=>{
 try{
 const {pathname,searchParams:q}=new URL(req.url,'http://127.0.0.1:18762')
 if(req.headers.host!=='127.0.0.1:18762'||(req.headers.origin&&req.headers.origin!=='http://127.0.0.1:18762')){res.writeHead(403);return res.end()}
 const json=data=>{res.setHeader('content-type','application/json');res.end(JSON.stringify(data))}
 const parts=[]
 for await(const buf of req)parts.push(buf)
 const raw=Buffer.concat(parts)
 if(extraScenes&&/^\/api\/events\/\d+\/images$/.test(pathname)&&req.method==='POST'){
  const file=await new Response(raw,{headers:{'content-type':req.headers['content-type']}}).formData()
  const image=file.get('images')
  if(!image||!image.type.startsWith('image/'))throw Error('Photo attendue')
  const id=photos.length+10000
  const url='/film/gallery/'+id
  captures.set(url,{type:image.type,bytes:Buffer.from(await image.arrayBuffer())})
  photos.unshift({id,url,event:Number(pathname.split('/')[3]),owner:self,upload_date_time:new Date().toISOString()})
  res.statusCode=201
  return json({id})
 }
 if(captures.has(pathname)){
  const image=captures.get(pathname)
  res.setHeader('content-type',image.type)
  return res.end(image.bytes)
 }
 if(pathname==='/film/shot'&&req.method==='POST'&&req.headers['x-film']==='web'){
  const shot=JSON.parse(q.get('shot'))
  if(followup){
   if(!/^236[0-5]-/.test(shot.file))throw Error('Séquence de reprise attendue')
   shot.after=shot.file.startsWith('2360')||shot.file.startsWith('2361')?'2343-capacite.jpg':'2337-photo.jpg'
  }else if(/^236/.test(shot.file)||extraScenes!==/^23[1-5]\d-/.test(shot.file))throw Error('Mauvais dossier de tournage')
  if(!/^[a-z0-9-]+\.jpg$/.test(shot.file)||raw[0]!==255||raw[1]!==216||!shot.ids.every(id=>audit.some(row=>row.id===id)))throw Error('Invalid capture')
  writeFileSync(resolve(out,shot.file),raw)
  const i=index.findIndex(x=>x.file===shot.file)
  if(i<0)index.push(shot);else index[i]=shot
  const key=file=>file.replace('0430-signalement','0428-signalement').replace('0431-traite','0429-traite')
  index.sort((a,b)=>key(a.file).localeCompare(key(b.file)))
  writeFileSync(indexFile,JSON.stringify(index,null,2)+'\n')
  return json({saved:shot.file})
 }
 if(pathname==='/film/clips'&&req.method==='POST'&&req.headers['x-film']==='web'&&raw.readUInt32BE(0)===0x1a45dfa3){
  writeFileSync(resolve(out,'studio.webm'),raw)
  return json({bytes:raw.length})
 }
 if(/^\/api\/places\/\d+\/photos\/\d+$/.test(pathname)){
  const image=byId(messages,pathname.split('/').at(-1))
  res.setHeader('content-type','image/jpeg')
  return res.end(Buffer.from(image.photo.$binary,'base64'))
 }
 if(extraScenes&&['studio.webm','invitation.png'].includes(pathname.slice(6))&&pathname.startsWith('/film/')){
  const movie=pathname.endsWith('webm')
  const file=resolve(out,'../web',movie?'studio.webm':'exports/invitation.png')
  res.setHeader('content-type',movie?'video/webm':'image/png')
  res.setHeader('content-length',statSync(file).size)
  return createReadStream(file).pipe(res)
 }
 if(pathname==='/film/west.geojson')return json(west)
 if(pathname==='/film/state'){
  state=Object.fromEntries(q)
  if(state.beforeExpense){const i=money.findIndex(m=>m.event===slugs.galibier&&m.name==='Panier supplémentaire');if(i>=0)money.splice(i,1)}
  self.scope=state.role||'Admin'
  onboarding.create_invitation=state.intro!=='1'
  return json({slugs,now})
 }
 if(/^\/api\/(events|associations)\/\d+\/expenses(\/report|\/year\/\d+)?$/.test(pathname)){
  const [,,scope,id]=pathname.split('/')
  const data=money.filter(m=>scope==='events'?m.event===+id:(!q.has('start')||Date.parse(m.date)>=Date.parse(q.get('start')))&&(!q.has('end')||Date.parse(m.date)<Date.parse(q.get('end')))).map(m=>[m.date,m.name,m.amount/100].join(';'))
  res.setHeader('content-type','text/csv')
  return res.end(['Date;Dépense;Montant',...data].join('\n'))
 }
 if(req.method==='GET'&&/^\/api\/journeys\/\d+\/file$/.test(pathname)){
  res.setHeader('content-type','application/gpx+xml')
  return res.end(readFileSync(resolve(out,'../maps/galibier.gpx')))
 }
 if(pathname.startsWith('/api/'))return json(response(pathname.slice(5),q,raw.length&&req.headers['content-type']?.includes('json')?JSON.parse(raw):{},req.method,res))

 if(/^\/cache\/(ofm|dem)\/[a-zA-Z0-9_,%./-]+$/.test(pathname)){
  const response=await fetch('http://127.0.0.1:18761'+pathname,{signal:AbortSignal.timeout(14000)})
  if(!response.ok){res.writeHead(response.status);return res.end()}
  res.setHeader('content-type',response.headers.get('content-type'))
  res.setHeader('cache-control','private, max-age=3600')
  if(pathname.endsWith('/planet'))return res.end((await response.text()).replaceAll('127.0.0.1:18761/','127.0.0.1:18762/'))
  return res.end(Buffer.from(await response.arrayBuffer()))
 }
 const local=pathname.startsWith('/media/')
 const base=local?resolve(media,'media'):dist
 let file=resolve(base,'.'+decodeURIComponent(local?pathname.slice(6):pathname))
 if(!file.startsWith(base+'/')&&file!==base)throw Error('Invalid path')
 if(!local&&!extname(file))file=resolve(dist,'index.html')
 if(!existsSync(file)||!statSync(file).isFile()){res.writeHead(404);return res.end()}
 res.setHeader('content-type',files[extname(file)]||'application/octet-stream')
 if(!local&&/(?:cartography[^/]*\.js|\.html)$/.test(file)){
  const body=readFileSync(file,'utf8').replaceAll('https://tiles.openfreemap.org/','http://127.0.0.1:18762/cache/ofm/').replaceAll('https://s3.amazonaws.com/elevation-tiles-prod/terrarium/','http://127.0.0.1:18762/cache/dem/').replace("connect-src ","connect-src 'self' ").replace("img-src ","img-src 'self' ")
  return res.end(body)
 }
 res.setHeader('content-length',statSync(file).size)
 createReadStream(file).pipe(res)
 }catch(err){console.error(err.message);res.writeHead(500);res.end()}
}).listen(18762,'127.0.0.1',()=>console.log('Film web local · 127.0.0.1:18762'))
