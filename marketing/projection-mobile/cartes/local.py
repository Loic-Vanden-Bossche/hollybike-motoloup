"""Lecture hors ligne des WebViews de l'application et des données du studio."""

import mimetypes
import re
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
DRIVERS = ROOT / "marketing/presentation/maps"
MAPS = ROOT / "packages/app/assets/ride_map"
DATA = ROOT / "packages/app/tool/studio/data"
CACHE = ROOT / "marketing/.cache/film-tiles"
SOURCE = ROOT / "marketing/output/presentation-client/raw/maps"
OUTPUT = ROOT / "marketing/output/projection-mobile/maps"
ORIGIN = "http://127.0.0.1:18761"
VENDORS = {
    "ofm": "https://tiles.openfreemap.org/",
    "dem": "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/",
}


def local(text):
    for key, url in VENDORS.items():
        text = text.replace(url, f"{ORIGIN}/cache/{key}/")
    return text


class Driver(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def send(self, data, mime, cache=False):
        self.send_response(200)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "private, max-age=3600" if cache else "no-store")
        self.end_headers()
        try:
            self.wfile.write(data)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def do_GET(self):
        path = urllib.parse.unquote(self.path.split("?")[0]).lstrip("/")
        if not path:
            return self.send(b"<title>HollyBike - projection en plein jour</title>", "text/html")
        if ".." in path or "//" in path or not re.fullmatch(r"[\w ./,-]+", path):
            return self.send_error(404)
        if path.startswith("cache/"):
            _, key, name = path.split("/", 2)
            if key not in VENDORS:
                return self.send_error(404)
            fname = (
                CACHE
                / key
                / ("source.json" if name == "planet" else name.replace("planet", "tiles", 1))
            )
            if not fname.is_file():
                print("Absent du cache", path, flush=True)
                return self.send_error(404)
            if name == "planet":
                return self.send(local(fname.read_text()).encode(), "application/json", True)
            return self.send(
                fname.read_bytes(),
                "image/png" if name.endswith(".png") else "application/x-protobuf",
                True,
            )
        if path.startswith("data/"):
            fname = DATA / path[5:]
        elif path in ("bridge.js", "scenario.js", "rain.js"):
            fname = DRIVERS / path
        elif path in ("studio.json", "loop.json"):
            fname = SOURCE / path
        elif path == "guidance.json":
            fname = OUTPUT / path
        else:
            fname = MAPS / path
        if not fname.is_file():
            return self.send_error(404)
        data = fname.read_bytes()
        if path.endswith(".html"):
            html = (
                local(data.decode())
                .replace("connect-src ", "connect-src 'self' ")
                .replace("img-src ", "img-src 'self' ")
            )
            html = html.replace(
                "<head>", '<head><script src="bridge.js"></script><script src="rain.js"></script>'
            )
            data = html.replace("</body>", '<script src="scenario.js"></script></body>').encode()
        elif path == "cartography.js":
            data = local(data.decode()).encode()
        return self.send(data, mimetypes.guess_type(str(fname))[0] or "application/octet-stream")

    def do_POST(self):
        if self.headers.get("Origin") != ORIGIN or not re.fullmatch(
            r"/([a-z0-9-]+/\d+\.jpg|[a-z0-9-]+\.(?:json|jpg))", self.path
        ):
            return self.send_error(400)
        n = int(self.headers.get("Content-Length", 0))
        if not 0 < n < 8000000:
            return self.send_error(413)
        f = OUTPUT / self.path[1:]
        f.parent.mkdir(exist_ok=True, parents=True)
        f.write_bytes(self.rfile.read(n))
        self.send(b"ok", "text/plain")


if __name__ == "__main__":
    OUTPUT.mkdir(exist_ok=True, parents=True)
    ThreadingHTTPServer(("127.0.0.1", 18761), Driver).serve_forever()
