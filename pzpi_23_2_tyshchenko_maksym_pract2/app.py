"""Dependency-free educational REST API for deployment experiments."""
import argparse
import json
import os
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit


ITEMS = [{"id": 1, "name": "Notebook"}, {"id": 2, "name": "Pen"}]
FAULTS = ("none", "http500", "slow", "unready")


def make_server(host="127.0.0.1", port=0, version="1.0.0", fault="none"):
    """Create a server configured for one release slot."""
    if fault not in FAULTS:
        raise ValueError("Unknown fault mode")

    class Handler(BaseHTTPRequestHandler):
        def respond(self, status, payload):
            body = json.dumps(payload).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            try:
                self.wfile.write(body)
            except (BrokenPipeError, ConnectionResetError):
                pass

        def do_GET(self):
            path = urlsplit(self.path).path
            if path == "/live":
                self.respond(200, {"status": "alive"})
            elif path == "/health":
                ready = fault != "unready"
                self.respond(
                    200 if ready else 503,
                    {"status": "ok" if ready else "not-ready", "version": version},
                )
            elif path == "/api/items":
                # Fault injection is enabled only in the educational lab.
                if self.headers.get("X-Lab-Production") == "1":
                    if fault == "http500":
                        self.respond(500, {"error": "injected fault"})
                        return
                    if fault == "slow":
                        time.sleep(0.35)
                self.respond(200, {"version": version, "items": ITEMS})
            elif path == "/":
                self.respond(
                    200,
                    {"service": "inventory-api", "version": version,
                     "endpoints": ["/live", "/health", "/api/items"]},
                )
            else:
                self.respond(404, {"error": "not found"})

        def log_message(self, fmt, *args):
            pass

    return ThreadingHTTPServer((host, port), Handler)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--host", default=os.getenv("HOST", "127.0.0.1"))
    parser.add_argument("--port", type=int, default=int(os.getenv("PORT", "8080")))
    parser.add_argument("--version", default=os.getenv("APP_VERSION", "1.0.0"))
    parser.add_argument("--fault", choices=FAULTS, default=os.getenv("APP_FAULT", "none"))
    args = parser.parse_args()
    server = make_server(args.host, args.port, args.version, args.fault)
    print(f"API {args.version} listening at {server.server_address}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
