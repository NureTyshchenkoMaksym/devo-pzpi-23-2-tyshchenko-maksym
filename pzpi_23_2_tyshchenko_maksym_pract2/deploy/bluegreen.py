"""Blue-Green lab: real HTTP routing with an automatic rollback gate."""
import argparse
import json
import threading
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from app import make_server
from deploy.health import measure, passes, ready, request, valid_items


@contextmanager
def serving(server):
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        yield f"http://127.0.0.1:{server.server_address[1]}"
    finally:
        server.shutdown()
        server.server_close()
        thread.join()


class Router:
    """A small lab proxy. Each request resolves exactly one active slot."""
    def __init__(self, blue, green):
        self.targets = {"blue": blue, "green": green}
        self._active = "blue"
        self.lock = threading.Lock()

    @property
    def active(self):
        with self.lock:
            return self._active

    def switch(self, slot):
        if slot not in self.targets:
            raise ValueError("Unknown slot")
        with self.lock:
            self._active = slot

    def server(self, port=0):
        router = self

        class Proxy(BaseHTTPRequestHandler):
            def do_GET(self):
                slot = router.active
                # Restrict the lab proxy to paths of its own API.
                if self.path not in ("/", "/live", "/health", "/api/items"):
                    self.send_error(404)
                    return
                url = router.targets[slot] + self.path
                try:
                    with urlopen(Request(url, headers={"X-Lab-Production": "1"}),
                                 timeout=1.4) as res:
                        status, body = res.status, res.read()
                except HTTPError as error:
                    status, body = error.code, error.read()
                    error.close()
                except (URLError, OSError, TimeoutError):
                    status, body = 502, b'{"error":"upstream unavailable"}'
                self.send_response(status)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.send_header("X-Lab-Slot", slot)
                self.end_headers()
                try:
                    self.wfile.write(body)
                except (BrokenPipeError, ConnectionResetError):
                    pass

            def log_message(self, fmt, *args):
                pass

        return ThreadingHTTPServer(("127.0.0.1", port), Proxy)


def deploy(blue_url, green_url, old, new, count=20, emit=print):
    """Validate baseline, preflight candidate, switch, observe, or rollback."""
    router = Router(blue_url, green_url)
    with serving(router.server()) as proxy:
        if not ready(proxy, old) or not passes(measure(proxy, old, count)):
            raise RuntimeError("No verified stable baseline; abort deployment")
        emit(f"ACTIVE blue ({old}); baseline verified")
        if not ready(green_url, new):
            emit("ABORT: candidate not ready; blue remains active")
            return {"outcome": "rejected", "active": router.active, "version": old}
        if not valid_items(request(green_url, "/api/items"), new):
            emit("ABORT: candidate smoke test failed; blue remains active")
            return {"outcome": "rejected", "active": router.active, "version": old}
        emit("PRE-CHECK green: 3 consecutive readiness checks + smoke PASS")
        router.switch("green")
        emit(f"SWITCH blue -> green ({new})")
        metrics = measure(proxy, new, count)
        emit("MONITOR " + json.dumps(metrics))
        if ready(proxy, new) and passes(metrics):
            emit("PROMOTE green; previous slot retained during lab run")
            return {"outcome": "promoted", "active": router.active, "version": new}
        emit("ROLLBACK required: health or metric gate failed")
        router.switch("blue")
        recovered = ready(proxy, old) and passes(measure(proxy, old, count))
        if not recovered:
            raise RuntimeError("Rollback verification failed; alert operator")
        actual = request(proxy, "/api/items").data.get("version")
        emit(f"ROLLBACK verified: active={router.active}; version={actual}")
        return {"outcome": "rolled_back", "active": router.active, "version": actual}


def local_scenario(fault, count=20, emit=print):
    with serving(make_server(version="1.0.0")) as blue:
        with serving(make_server(version="2.0.0", fault=fault)) as green:
            return deploy(blue, green, "1.0.0", "2.0.0", count, emit)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--scenario", choices=("all", "none", "http500", "slow", "unready"),
                        default="all")
    parser.add_argument("--blue-url")
    parser.add_argument("--green-url")
    parser.add_argument("--blue-version", default="1.0.0")
    parser.add_argument("--green-version", default="2.0.0")
    parser.add_argument("--expect", choices=("promoted", "rolled_back", "rejected"))
    args = parser.parse_args()
    if bool(args.blue_url) != bool(args.green_url):
        parser.error("Provide both external slot URLs")
    if args.blue_url:
        result = deploy(args.blue_url, args.green_url, args.blue_version,
                        args.green_version)
        print("RESULT " + json.dumps(result))
        expected = args.expect or "promoted"
        raise SystemExit(0 if result["outcome"] == expected else 1)
    scenarios = ("none", "http500", "slow", "unready") if args.scenario == "all" else (
        args.scenario,)
    for fault in scenarios:
        print(f"\nSCENARIO {fault}")
        result = local_scenario(fault)
        print("RESULT " + json.dumps(result))
        expected = {"none": "promoted", "http500": "rolled_back",
                    "slow": "rolled_back", "unready": "rejected"}[fault]
        if result["outcome"] != expected:
            raise SystemExit(1)


if __name__ == "__main__":
    main()
