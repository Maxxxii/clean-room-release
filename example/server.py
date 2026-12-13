"""Tiny example service: answers GET /health. Reads its config with PyYAML (system package python3-yaml)."""
import json
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

import yaml  # works only if python3-yaml is declared in packages.txt

CONFIG = yaml.safe_load((Path(__file__).parent / "config.yaml").read_text())


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/health":
            self.send_error(404)
            return
        body = json.dumps({"status": "ok", "version": CONFIG["version"]}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    HTTPServer(("127.0.0.1", CONFIG["port"]), Handler).serve_forever()
