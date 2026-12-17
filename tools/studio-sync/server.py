"""Local file server for the GownoSync Studio plugin.

Serves the scripts mapped in default.project.json as JSON so the plugin can
mirror them into the open place. Runs at Windows login (see README.md);
after a `git pull` the plugin picks up the new code within a few seconds.

GET /state?since=<hash>  -> {"hash": ..., "changed": false}  or the full tree
"""
import hashlib
import json
import os
import socket
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

PORT = 34873
REPO = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(__file__), "..", ".."))
EXTS = (".luau", ".lua")


def class_and_name(filename):
    base = filename
    for ext in EXTS:
        if base.endswith(ext):
            base = base[: -len(ext)]
            break
    else:
        return None, None
    if base.endswith(".server"):
        return "Script", base[: -len(".server")]
    if base.endswith(".client"):
        return "LocalScript", base[: -len(".client")]
    return "ModuleScript", base


def walk_dir(path):
    """Return a node list for a directory, Rojo-style (init files not used here)."""
    children = []
    for entry in sorted(os.listdir(path)):
        full = os.path.join(path, entry)
        if os.path.isdir(full):
            children.append({"name": entry, "class": "Folder", "children": walk_dir(full)})
        else:
            cls, name = class_and_name(entry)
            if cls:
                with open(full, "r", encoding="utf-8") as f:
                    src = f.read().replace("\r\n", "\n")
                children.append({"name": name, "class": cls, "source": src})
    return children


def collect_roots(tree, parent_path, out):
    for key, node in tree.items():
        if key.startswith("$") or not isinstance(node, dict):
            continue
        here = parent_path + [key]
        if "$path" in node:
            p = os.path.join(REPO, node["$path"])
            if os.path.isdir(p):
                out.append({"path": here, "children": walk_dir(p)})
        else:
            collect_roots(node, here, out)


def build_state():
    with open(os.path.join(REPO, "default.project.json"), "r", encoding="utf-8") as f:
        project = json.load(f)
    roots = []
    collect_roots(project["tree"], [], roots)
    # Simple $properties on services (e.g. Workspace.FallenPartsDestroyHeight, Lighting.ClockTime).
    props = []
    for key, node in project["tree"].items():
        if key.startswith("$") or not isinstance(node, dict):
            continue
        simple = {k: v for k, v in node.get("$properties", {}).items()
                  if isinstance(v, (int, float, bool, str))}
        if simple:
            props.append({"service": key, "properties": simple})
    body = json.dumps([roots, props], sort_keys=True)
    h = hashlib.sha1(body.encode("utf-8")).hexdigest()
    return h, roots, props, project.get("name", "")


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlparse(self.path)
        if url.path != "/state":
            self.send_response(404)
            self.end_headers()
            return
        since = parse_qs(url.query).get("since", [""])[0]
        try:
            h, roots, props, name = build_state()
            payload = {"hash": h, "project": name, "changed": since != h}
            if since != h:
                payload["roots"] = roots
                payload["properties"] = props
            data = json.dumps(payload).encode("utf-8")
            self.send_response(200)
        except Exception as e:  # e.g. mid-checkout; plugin just retries
            data = json.dumps({"error": str(e)}).encode("utf-8")
            self.send_response(500)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *args):
        pass


class ThreadingHTTPServerV6(ThreadingHTTPServer):
    address_family = socket.AF_INET6


if __name__ == "__main__":
    # Bind both IPv6 ::1 and IPv4 127.0.0.1 so `localhost` connects immediately on Windows.
    try:
        v6 = ThreadingHTTPServerV6(("::1", PORT), Handler)
        threading.Thread(target=v6.serve_forever, daemon=True).start()
    except OSError:
        pass
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
