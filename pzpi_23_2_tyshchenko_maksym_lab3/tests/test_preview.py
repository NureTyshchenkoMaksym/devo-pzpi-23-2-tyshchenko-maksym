#!/usr/bin/env python3
"""Real offline tests: source invariants and HTTP behavior of an HTML-only preview."""
from functools import partial
from http.server import ThreadingHTTPServer
from pathlib import Path
from threading import Thread
from urllib.request import urlopen
from urllib.error import HTTPError
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "code"))
from preview import PreviewHandler, ROOT as WEBROOT

dockerfile = (ROOT / "Dockerfile").read_text()
conf = (ROOT / "apache/httpd.conf").read_text()
for s in ["FROM alpine:3.23", "apk add --no-cache apache2", "RUN httpd -t",
          "EXPOSE 80", 'CMD ["httpd", "-D", "FOREGROUND"]']:
    assert s in dockerfile, s
for s in ["ServerName ${SERVER_NAME}", "Listen 80", "ErrorDocument 404 /404.html",
          'ErrorLog "/var/log/apache2/error.log"',
          'CustomLog "/var/log/apache2/access.log" common', "CustomLog /dev/stdout common"]:
    assert s in conf, s
print("Dockerfile/config required directives: PASS (static check)")
with ThreadingHTTPServer(("127.0.0.1", 0), partial(PreviewHandler, directory=str(WEBROOT))) as server:
    thread = Thread(target=server.serve_forever, daemon=True)
    thread.start()
    base = f"http://127.0.0.1:{server.server_port}"
    try:
        with urlopen(base + "/") as response:
            body = response.read().decode()
            assert response.status == 200
            assert "Тищенко Максим" in body and "ПЗПІ-23-2" in body
        print("GET / : HTTP 200, student and group: PASS")
        with urlopen(base + "/style.css") as response:
            assert response.status == 200 and "text/css" in response.headers["Content-Type"]
        print("GET /style.css : HTTP 200, CSS: PASS")
        try:
            urlopen(base + "/missing")
            raise AssertionError("Expected HTTP 404")
        except HTTPError as e:
            assert e.code == 404 and e.read() == (WEBROOT / "404.html").read_bytes()
        print("GET /missing : custom HTTP 404: PASS")
    finally:
        server.shutdown()
        thread.join()
print("Preview tests finished. Apache/Docker runtime NOT tested.")
