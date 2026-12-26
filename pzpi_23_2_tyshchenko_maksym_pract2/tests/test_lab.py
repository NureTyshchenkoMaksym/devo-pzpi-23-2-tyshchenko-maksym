import unittest

from app import make_server
from deploy.bluegreen import local_scenario, serving
from deploy.health import Response, passes, ready, request, summarize, valid_items


class ApiTests(unittest.TestCase):
    def test_health_and_live(self):
        with serving(make_server(version="test")) as url:
            self.assertTrue(ready(url, "test", attempts=3, pause=0))
            self.assertEqual(request(url, "/live").status, 200)

    def test_items_and_404(self):
        with serving(make_server(version="test")) as url:
            self.assertTrue(valid_items(request(url, "/api/items"), "test"))
            self.assertEqual(request(url, "/absent").status, 404)

    def test_fault_only_through_production_path(self):
        with serving(make_server(version="test", fault="http500")) as url:
            self.assertEqual(request(url, "/api/items").status, 200)
            self.assertEqual(request(url, "/api/items",
                                     {"X-Lab-Production": "1"}).status, 500)


class GateTests(unittest.TestCase):
    def test_error_threshold(self):
        ok = Response(200, {"version": "v", "items": [{"id": 1, "name": "a"},
                                                      {"id": 2, "name": "b"}]}, 10)
        bad = Response(500, {}, 10)
        self.assertFalse(passes(summarize([ok] * 19 + [bad], "v")))

    def test_p95_nearest_rank(self):
        payload = {"version": "v", "items": [{"id": 1, "name": "a"},
                                              {"id": 2, "name": "b"}]}
        metrics = summarize([Response(200, payload, i) for i in range(1, 21)], "v")
        self.assertEqual(metrics["p95_ms"], 19)

    def test_invalid_response(self):
        self.assertFalse(passes(summarize([Response(200, {"version": "bad"}, 1)], "v")))


class BlueGreenTests(unittest.TestCase):
    def experiment(self, fault):
        return local_scenario(fault, count=5, emit=lambda message: None)

    def test_success(self):
        self.assertEqual(self.experiment("none")["active"], "green")

    def test_http_rollback(self):
        result = self.experiment("http500")
        self.assertEqual(result["outcome"], "rolled_back")
        self.assertEqual(result["version"], "1.0.0")

    def test_latency_rollback(self):
        self.assertEqual(self.experiment("slow")["outcome"], "rolled_back")

    def test_readiness_reject(self):
        self.assertEqual(self.experiment("unready")["outcome"], "rejected")


if __name__ == "__main__":
    unittest.main()
