import http from 'node:http'
import {mkdirSync,writeFileSync,readFileSync,existsSync} from 'node:fs'
import {resolve,extname} from 'node:path'
import {fileURLToPath} from 'node:url'
const dir=fileURLToPath(new URL('../../output/presentation-client/raw/web/exports/',import.meta.url))
const types={'.csv':'text/plain; charset=utf-8','.ics':'text/plain; charset=utf-8','.jpg':'image/jpeg','.pdf':'application/pdf','.png':'image/png','.gpx':'application/gpx+xml'}
mkdirSync(dir,{recursive:true})
http.createServer(async(req,res)=>{
 const reject=()=>{res.writeHead(400);res.end()}
 const name=req.url.slice(1)
 if(req.headers.host!=='127.0.0.1:18763'||!/^([a-z]+)\.(csv|ics|jpg|gpx|pdf|png)$/.test(name))return reject()
 const file=resolve(dir,name)
 if(req.method==='POST'&&req.headers['x-film']==='web'&&Number(req.headers['content-length'])<10000000){
  const chunks=[]
  for await(const buf of req)chunks.push(buf)
  writeFileSync(file,Buffer.concat(chunks));return res.end('ok')
 }
 if(req.method!=='GET'||!existsSync(file))return reject()
 res.setHeader('content-type',types[extname(name)]);res.end(readFileSync(file))
}).listen(18763,'127.0.0.1')
