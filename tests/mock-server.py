#!/usr/bin/env python3
"""
Minimal mock UNITH API server for testing.

Routes are configured via JSON files in /tmp/mock_routes/.
Each file is named after the route pattern (URL-safe) and contains:
  { "status": 200, "body": { ... } }

If no route file exists, returns 404.

Special behaviors:
  - POST /auth/token: validates email+secretkey in body
  - Reads X-Mock-Status header to force a specific status code (for retry tests)
  - Reads X-Mock-Sequence header for multi-response sequences (e.g., "500,200")
"""

import http.server
import json
import os
import sys
import tempfile
import threading

PORT = int(os.environ.get("MOCK_PORT", "9999"))
ROUTES_DIR = os.environ.get("MOCK_ROUTES_DIR", os.path.join(tempfile.gettempdir(), "mock_routes"))
# Track call sequence per path for X-Mock-Sequence
_sequence_counters = {}
_lock = threading.Lock()


class MockHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        # Suppress request logs unless DEBUG is set
        if os.environ.get("MOCK_DEBUG"):
            super().log_message(fmt, *args)

    def _read_body(self):
        length = int(self.headers.get("Content-Length", 0))
        if length > 0:
            return self.rfile.read(length)
        return b""

    def _get_sequence_status(self, path):
        """Handle X-Mock-Sequence header: comma-separated status codes returned in order."""
        seq = self.headers.get("X-Mock-Sequence")
        if not seq:
            return None
        statuses = [int(s.strip()) for s in seq.split(",")]
        with _lock:
            key = f"{self.command}:{path}"
            idx = _sequence_counters.get(key, 0)
            _sequence_counters[key] = idx + 1
        if idx < len(statuses):
            return statuses[idx]
        return statuses[-1]  # repeat last status

    def _route_key(self, path):
        """Convert URL path to a route filename."""
        # /auth/token -> auth_token
        return path.strip("/").replace("/", "_")

    def _load_route(self, path):
        """Load a canned response from ROUTES_DIR.
        Tries method-specific file first (e.g., head_id.delete.json),
        then falls back to generic (e.g., head_id.json)."""
        key = self._route_key(path)
        method = self.command.lower()
        # Try method-specific route first
        method_filepath = os.path.join(ROUTES_DIR, f"{key}.{method}.json")
        if os.path.exists(method_filepath):
            with open(method_filepath) as f:
                return json.load(f)
        # Fall back to generic route
        filepath = os.path.join(ROUTES_DIR, f"{key}.json")
        if os.path.exists(filepath):
            with open(filepath) as f:
                return json.load(f)
        return None

    def _handle(self):
        path = self.path.split("?")[0]  # strip query params
        body = self._read_body()

        # --- Forced status via header ---
        forced = self.headers.get("X-Mock-Status")
        seq_status = self._get_sequence_status(path)

        # --- Auth endpoint ---
        if path == "/auth/token" and self.command == "POST":
            return self._handle_auth(body, forced_status=forced, seq_status=seq_status)

        # --- Route lookup ---
        route = self._load_route(path)

        status = seq_status or (int(forced) if forced else None)

        if route:
            code = status or route.get("status", 200)
            resp_body = route.get("body", {})
        elif status:
            code = status
            resp_body = {"error": f"Mock forced status {code}"}
        else:
            code = 404
            resp_body = {"error": f"No mock route for {self.command} {path}"}

        self._send(code, resp_body)

    def _handle_auth(self, body, forced_status=None, seq_status=None):
        status = seq_status or (int(forced_status) if forced_status else None)

        try:
            data = json.loads(body) if body else {}
        except json.JSONDecodeError:
            self._send(400, {"message": "Invalid JSON"})
            return

        email = data.get("email", "")
        key = data.get("secretkey", "")

        if status:
            if 200 <= status < 300:
                self._send(status, {"token": "mock-token-valid-7-days"})
            else:
                self._send(status, {"message": f"Forced error {status}"})
            return

        if not email or not key:
            self._send(400, {"message": "email and secretkey are required"})
            return

        if key == "bad-key":
            self._send(401, {"message": "Invalid credentials"})
            return

        self._send(200, {"token": "mock-token-valid-7-days"})

    def _send(self, code, body):
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        payload = json.dumps(body).encode()
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def do_GET(self):
        self._handle()

    def do_POST(self):
        self._handle()

    def do_PUT(self):
        self._handle()

    def do_DELETE(self):
        self._handle()


def main():
    os.makedirs(ROUTES_DIR, exist_ok=True)
    server = http.server.HTTPServer(("0.0.0.0", PORT), MockHandler)
    print(f"Mock UNITH API running on port {PORT}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
