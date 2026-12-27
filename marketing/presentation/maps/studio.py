"""Loopback driver for the Android ride WebViews. Run from HollyBike via python3."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import mimetypes,re,threading,urllib.request,urllib.parse
from pathlib import Path
here=Path(__file__).resolve().parent
repo=here.parents[2]
maps=repo/'packages/app/assets/ride_map'
fixtures=repo/'packages/app/tool/studio/data'
output=repo/'marketing/output/presentation-client/raw/maps'
output.mkdir(exist_ok=True,parents=True)
tileRoot=repo/'marketing/.cache/film-tiles'
origin='http://127.0.0.1:18761'
vendors={'ofm':'https://tiles.openfreemap.org/','dem':'https://s3.amazonaws.com/elevation-tiles-prod/terrarium/'}
lock=threading.Semaphore(6)

def rewrite(s):
 for k,v in vendors.items():s=s.replace(v,origin+'/cache/'+k+'/')
 return s

class Studio(BaseHTTPRequestHandler):
 def log_message(self,*a):pass
 def reply(self,b,mime,static=False):
  self.send_response(200)
  self.send_header('Content-Type',mime)
  self.send_header('Content-Length',str(len(b)))
  self.send_header('Cache-Control','private, max-age=3600' if static else 'no-store')
  self.end_headers()
  try:self.wfile.write(b)
  except (BrokenPipeError, ConnectionResetError):pass  # cancelled tile
 def do_GET(self):
  p=urllib.parse.unquote(self.path.split('?')[0]).lstrip('/')
  if not p:return self.reply(b'<title>HollyBike - atelier cartes</title>','text/html')
  if '..' in p or '//' in p or not re.fullmatch(r'[\w ./,-]+',p):return self.send_error(404)
  if p.startswith('cache/'):
   if p.count('/')<2:return self.send_error(404)
   _,key,name=p.split('/',2)
   if key not in vendors or name.startswith('/'):return self.send_error(404)
   file=tileRoot/key/name.replace('planet','tiles',1) if name!='planet' else tileRoot/key/'source.json'
   if not file.exists():
    with lock:
     try:
      url=vendors[key]+urllib.parse.quote(name,safe=',/')
      with urllib.request.urlopen(urllib.request.Request(url,headers={'User-Agent':'HollyBike/1.0 (product demo)'}),timeout=10) as r:
       data=r.read()
      if data[:2]==b'\x1f\x8b': data=__import__('gzip').decompress(data)
      file.parent.mkdir(exist_ok=True,parents=True)
      file.write_bytes(data)
     except Exception as e:
      print(p,e,flush=True);return self.send_error(502)
   b=file.read_bytes()
   if name=='planet':return self.reply(rewrite(b.decode()).encode(),'application/json',True)
   return self.reply(b,'image/png' if name.endswith('.png') else 'application/x-protobuf',True)
  if p.startswith('data/'):f=fixtures/p[5:]
  elif p.startswith('stills/'):f=output/p
  elif p in ('bridge.js','scenario.js'):f=here/p
  elif p in ('guidance.json','studio.json'):f=output/p
  else:f=maps/p
  if not f.is_file():return self.send_error(404)
  b=f.read_bytes()
  if p.endswith('.html'):
   s=rewrite(b.decode()).replace("connect-src ","connect-src 'self' ").replace("img-src ","img-src 'self' ")
   s=s.replace('<head>', '<head><script src="bridge.js"></script>').replace('</body>','<script src="scenario.js"></script></body>')
   b=s.encode()
  if p=='cartography.js': b=rewrite(b.decode()).encode()
  return self.reply(b,mimetypes.guess_type(str(f))[0] or 'application/octet-stream')
 def do_POST(self):
  if self.headers.get('Origin')!=origin or not re.fullmatch(r'/([a-z0-9-]+/\d+\.jpg|[a-z0-9-]+\.(?:gpx|json|jpg))',self.path):
   return self.send_error(400)
  f=output/self.path[1:]
  f.parent.mkdir(exist_ok=True,parents=True)
  n=int(self.headers.get('Content-Length',0))
  if not 0<n<8000000:return self.send_error(413)
  f.write_bytes(self.rfile.read(n));self.reply(b'ok','text/plain')
if __name__=='__main__':
 ThreadingHTTPServer(('127.0.0.1',18761),Studio).serve_forever()
