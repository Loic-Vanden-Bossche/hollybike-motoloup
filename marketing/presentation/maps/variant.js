// Chrome MCP, prérequis maps/direct.js et maps/still.js, onglet réservé sur le serveur local.
async (p,direct,take,flyCam)=>{
 const tools = async (p,take)=>{
 const hit=async text=>p.evaluate(text=>{const el=[...document.querySelectorAll('button')].find(e=>e.innerText.trim()===text&&e.getClientRects().length);if(!el)throw Error(text);el.click()},text)
 const setUp=async()=>p.evaluate(async()=>{
  const base=window.flutter_inappwebview.callHandler
  const road=(await (await fetch('/studio.json')).json()).roadbook.doc
  const locations=[{id:1,category:'view',name:'Belvédère du Galibier',point:road.stops[3].point,address:'Route du Galibier',note:'Pause photo dans la montée du col'},{id:2,category:'parking',name:'Parking de La Grave',point:road.stops[1].point,address:'La Grave',note:'Point de regroupement avant le col'}]
  window.flutter_inappwebview.callHandler=async(t,m,d)=>{
   if(m==='places'&&d.op==='read'){const item=locations.find(x=>x.id===d.id);return {item,note:item.note,author:'Camille Roche',posts:[],editable:true}}
   if(m==='places')return d.op==='list'?locations:{locations:[]}
   if(m==='station')return {name:'Station de Valloire',point:road.stops[4].point}
   return base(t,m,d)
  }
  club=createClubPlaces(false)
 })
 const snap=async name=>{await p.waitForTimeout(500);await take(p,name,1.6)}
 return {hit,setUp,snap}
}
 const {hit,setUp,snap}=await tools(p,take)
 await direct(p,'roadbook',{initial:0},996,710,1.3)
 await p.evaluate(()=>location.hash='road-camera')
 const pic=name=>take(p,name,1.6)
 for (const name of ['Bourg','Mairie']){await p.evaluate(name=>{document.getElementById("add").click();document.querySelector('[type=search]').value=name;document.querySelector('#sheet form').requestSubmit()},name);await p.waitForSelector('.place-match');await p.evaluate(()=>document.querySelector('.place-match').click());await p.waitForTimeout(600)}await p.waitForTimeout(1200);await pic('book-pair')
 await p.evaluate(()=>{document.querySelector('#title').click(); const b=[...document.querySelectorAll('#sheet button')];b.find(el=>el.innerText=='Sinueux').click()});await pic('option-route');await p.evaluate(()=>document.querySelector('#sheet form').requestSubmit());await p.waitForTimeout(1000);await pic('option-result')
 await setUp()
 await p.waitForTimeout(600)
 await p.evaluate(()=>document.getElementById('addresses').click())
 await snap('option-club');await p.getByText('Parking de La Grave',{exact:true}).first().evaluate(e=>e.click());await p.waitForTimeout(600)
 await snap('option-parking');await hit('Ajouter au roadbook');await p.waitForTimeout(600)
 await hit('Ajouter au parcours');await p.waitForTimeout(1000);await snap('option-halte');await p.evaluate(()=>document.getElementById('add').click());await hit('Station sur le trajet');await p.waitForTimeout(550)
 await p.evaluate(()=>{const sel=document.querySelector('#sheet select');sel.value='2';sel.dispatchEvent(new Event('change'))});await snap('option-station');await hit('Ajouter au parcours');await p.waitForTimeout(1200);await snap('option-plein');await hit('Retour au départ');await p.waitForTimeout(2200);await snap('option-retour')
 // Attendre le relief avant la première image du survol.
 await p.evaluate(()=>{filmClock.freeze();document.getElementById('fly').click();if(document.getElementById('flightEco').getAttribute('aria-pressed')==='true')document.getElementById('flightEco').click();for(let i=0;i<24;i++)studio.advance(i)});await p.waitForTimeout(1200)
 await p.evaluate(()=>map.setPixelRatio(1))
 for(let i=0;i<60;i++){
  const state=await p.evaluate(i=>studio.advance(i),i)
  if(state.loaded&&state.active)break
  await p.waitForTimeout(200)
 }
 for(let i=0;i<66;i+=6)await flyCam(p,i,i+6)
}
