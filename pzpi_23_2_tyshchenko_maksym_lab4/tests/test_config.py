"""Offline checks, plus a real loopback HTTP model (not Nginx or Ansible)."""
from pathlib import Path
from hashlib import sha256
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from threading import Thread
from urllib.request import Request, urlopen, build_opener, ProxyHandler
import configparser
import http.client
import re
import shlex
import yaml
from jinja2 import Environment, FileSystemLoader, StrictUndefined

ROOT = Path(__file__).resolve().parents[1]
configuration = configparser.ConfigParser()
configuration.read(ROOT / "ansible.cfg", encoding="utf-8")
assert configuration.getboolean("defaults", "host_key_checking")
inventory = (ROOT / "inventory.ini").read_text()
assert "[webservers]" in inventory and "[all:vars]" in inventory
host = next(line for line in inventory.splitlines() if line.startswith("web1 "))
args = dict(item.split("=", 1) for item in shlex.split(host)[1:])
assert args["ansible_host"] and args["ansible_ssh_private_key_file"]
assert "lab4_dedicated_target=false" in inventory
print("Inventory and SSH verification guard: PASS")

play = yaml.safe_load((ROOT / "site.yml").read_text())[0]
assert play["hosts"] == "webservers" and play["become"] is True
tasks = play["tasks"]
apt = next(t["ansible.builtin.apt"] for t in tasks if "ansible.builtin.apt" in t)
assert set(["curl", "git", "htop", "ca-certificates", "docker.io",
            "docker-cli", "docker-compose", "nginx"]).issubset(apt["name"])
assert apt["state"] == "present" and apt["update_cache"] and apt["cache_valid_time"] > 0
assert apt["policy_rc_d"] == 101
template_task = next(t for t in tasks if "ansible.builtin.template" in t)
assert template_task["notify"] == play["handlers"][0]["name"]
assert template_task["ansible.builtin.template"]["validate"] == "/usr/sbin/nginx -t -c %s"
assert template_task["ansible.builtin.template"]["backup"] is True
assert all(t["changed_when"] is False and t["when"] == "not ansible_check_mode"
           for t in tasks if "ansible.builtin.command" in t or "ansible.builtin.uri" in t)
print("YAML parsing and required task/handler invariants: PASS")

env = Environment(loader=FileSystemLoader(ROOT / "templates"),
                  undefined=StrictUndefined, keep_trailing_newline=True,
                  autoescape=False)
template = env.get_template("nginx.conf.j2")
default = template.render(**play["vars"])
assert "listen 80 default_server;" in default
assert "listen 127.0.0.1:18084;" in default
assert "proxy_pass http://127.0.0.1:18084;" in default
assert "server_name retro-garage.lab.local;" in default
assert default == template.render(**play["vars"])
assert "{{" not in default and "{%" not in default
print("Jinja2 render and repeat byte equality: PASS")
print("Rendered config SHA-256:", sha256(default.encode()).hexdigest())

# The model uses separate real loopback TCP endpoints and the rendered body.
# It does not execute Nginx directives or test Ansible runtime.
opener = build_opener(ProxyHandler({}))
class Backend(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("X-Backend-Host", self.headers.get("Host", ""))
        self.end_headers()
        self.wfile.write(self.server.body)

class Proxy(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass
    def do_GET(self):
        upstream = http.client.HTTPConnection("127.0.0.1", self.server.upstream, timeout=5)
        try:
            upstream.request("GET", self.path, headers={"Host": self.headers["Host"]})
            reply = upstream.getresponse()
            body = reply.read()
            self.send_response(reply.status)
            self.send_header("Content-Type", reply.getheader("Content-Type"))
            self.send_header("X-Backend-Host", reply.getheader("X-Backend-Host"))
            self.end_headers()
            self.wfile.write(body)
        finally:
            upstream.close()

with ThreadingHTTPServer(("127.0.0.1", 0), Backend) as backend, \
     ThreadingHTTPServer(("127.0.0.1", 0), Proxy) as proxy:
    values = dict(play["vars"], server_port=proxy.server_port,
                  backend_port=backend.server_port)
    rendered = template.render(**values)
    match = re.search(r"return 200 '([^']+)';", rendered)
    assert match
    backend.body = match.group(1).encode()
    proxy.upstream = int(re.search(r"proxy_pass http://127\.0\.0\.1:(\d+);", rendered).group(1))
    assert proxy.upstream == backend.server_port
    threads = [Thread(target=s.serve_forever, daemon=True) for s in (backend, proxy)]
    for th in threads:
        th.start()
    try:
        req = Request(f"http://127.0.0.1:{proxy.server_port}/",
                      headers={"Host": values["app_domain"]})
        with opener.open(req, timeout=5) as response:
            body = response.read().decode()
            assert response.status == 200
            assert "Configured via Ansible IaC!" in body and "Retro Garage" in body
            assert response.headers["X-Backend-Host"] == values["app_domain"]
            print("Python HTTP model: client -> proxy -> backend; HTTP", response.status)
            print("Forwarded Host:", response.headers["X-Backend-Host"])
            print("Response contains expected Retro Garage diagnostic content: PASS")
    finally:
        for server in (proxy, backend):
            server.shutdown()
        for th in threads:
            th.join()

hcl = (ROOT / "terraform/main.tf").read_text()
for declaration in (
    'source  = "kreuzwerker/docker"', 'resource "docker_network" "retro_garage"',
    'resource "docker_image" "nginx"', 'resource "docker_container" "nginx"',
    'image = docker_image.nginx.image_id', 'name = docker_network.retro_garage.name',
    'external = 8082', 'ip       = "127.0.0.1"', 'keep_locally = true'):
    assert declaration in hcl, declaration
# This is a lexical sanity check for our small file, not a general HCL parser.
unquoted = re.sub(r'"(?:\\.|[^"\\])*"', '""', hcl)
depth = 0
for c in unquoted:
    if c == "{":
        depth += 1
    elif c == "}":
        depth -= 1
        assert depth >= 0
assert depth == 0
print("Terraform resource references and brace balance (static): PASS")
print("Offline checks passed; no Ansible/Terraform/Nginx/Docker run claimed.")
