"""Health probes and business-traffic release gates."""
import argparse
import json
import math
import time
from dataclasses import dataclass
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen


@dataclass(frozen=True)
class Response:
    status: int
    data: dict
    ms: float


def request(url, path, headers=None, timeout=1.5):
    start = time.perf_counter()
    try:
        with urlopen(Request(url.rstrip("/") + path, headers=headers or {}),
                     timeout=timeout) as res:
            status = res.status
            data = res.read()
    except HTTPError as error:
        status = error.code
        data = error.read()
        error.close()
    except (URLError, TimeoutError, OSError):
        return Response(599, {}, (time.perf_counter() - start) * 1000)
    try:
        parsed = json.loads(data)
        payload = parsed if isinstance(parsed, dict) else {}
    except (UnicodeDecodeError, ValueError):
        payload = {}
    return Response(status, payload, (time.perf_counter() - start) * 1000)


def ready(url, expected, attempts=10, consecutive=3, pause=0.1):
    successes = 0
    for _ in range(attempts):
        res = request(url, "/health")
        if (res.status == 200 and res.data.get("status") == "ok"
                and res.data.get("version") == expected):
            successes += 1
            if successes >= consecutive:
                return True
        else:
            successes = 0
        time.sleep(pause)
    return False


def valid_items(res, version):
    items = res.data.get("items")
    return (res.status == 200 and res.data.get("version") == version
            and isinstance(items, list) and len(items) == 2
            and all(isinstance(item, dict) and "id" in item and "name" in item
                    for item in items))


def summarize(responses, version):
    if not responses:
        raise ValueError("At least one observation is required")
    n = len(responses)
    errors = sum(r.status >= 500 for r in responses)
    invalid = sum(r.status < 500 and not valid_items(r, version) for r in responses)
    ordered = sorted(r.ms for r in responses)
    p95 = ordered[math.ceil(0.95 * n) - 1]
    return {"requests": n, "http_5xx_or_network_pct": 100 * errors / n,
            "invalid_responses": invalid, "p95_ms": round(p95, 2)}


def passes(metrics, max_error_pct=5.0, max_p95_ms=250.0):
    return (metrics["http_5xx_or_network_pct"] < max_error_pct
            and metrics["invalid_responses"] == 0
            and metrics["p95_ms"] <= max_p95_ms)


def measure(url, version, count=20):
    return summarize([request(url, "/api/items") for _ in range(count)], version)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", required=True)
    parser.add_argument("--version", required=True)
    args = parser.parse_args()
    if not ready(args.url, args.version):
        raise SystemExit("Readiness failed")
    metrics = measure(args.url, args.version)
    print(json.dumps(metrics, ensure_ascii=False))
    raise SystemExit(0 if passes(metrics) else 1)


if __name__ == "__main__":
    main()
