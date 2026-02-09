"""
Public Application - Backend behind Pomerium

This app displays the identity headers injected by Pomerium.
It is accessible to ANY authenticated user (no group restriction).

Pomerium injects several headers:
  - X-Pomerium-Jwt-Assertion: Full JWT with user identity
  - X-Pomerium-Claim-Email: User's email
  - X-Pomerium-Claim-Groups: User's groups
  - X-Pomerium-Claim-User: User identifier

These headers let the backend know who is calling without
implementing any authentication logic itself.
"""

import os
import json
import base64
from http.server import HTTPServer, BaseHTTPRequestHandler

APP_NAME = os.environ.get("APP_NAME", "Public Application")
APP_COLOR = os.environ.get("APP_COLOR", "#4CAF50")
LISTEN_PORT = int(os.environ.get("LISTEN_PORT", "3000"))


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/healthz":
            self.send_response(200)
            self.send_header("Content-Type", "text/plain")
            self.end_headers()
            self.wfile.write(b"OK")
            return

        # Extract Pomerium identity headers
        jwt_assertion = self.headers.get("X-Pomerium-Jwt-Assertion", "")
        email = self.headers.get("X-Pomerium-Claim-Email", "unknown")
        groups = self.headers.get("X-Pomerium-Claim-Groups", "none")
        user = self.headers.get("X-Pomerium-Claim-User", "unknown")

        # Decode JWT payload (for display purposes)
        jwt_payload = {}
        if jwt_assertion:
            try:
                parts = jwt_assertion.split(".")
                if len(parts) >= 2:
                    # Add padding
                    payload = parts[1] + "=" * (4 - len(parts[1]) % 4)
                    jwt_payload = json.loads(base64.urlsafe_b64decode(payload))
            except Exception:
                jwt_payload = {"error": "could not decode JWT"}

        # Build response
        identity_headers = {}
        for key, value in self.headers.items():
            if key.lower().startswith("x-pomerium"):
                identity_headers[key] = value

        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.end_headers()

        html = f"""<!DOCTYPE html>
<html>
<head>
    <title>{APP_NAME}</title>
    <style>
        body {{ font-family: monospace; margin: 40px; background: #1a1a2e; color: #eee; }}
        h1 {{ color: {APP_COLOR}; }}
        .card {{ background: #16213e; padding: 20px; margin: 10px 0; border-radius: 8px;
                 border-left: 4px solid {APP_COLOR}; }}
        .label {{ color: #888; }}
        pre {{ background: #0f3460; padding: 15px; border-radius: 4px; overflow-x: auto;
               white-space: pre-wrap; word-wrap: break-word; }}
        table {{ border-collapse: collapse; width: 100%; }}
        td {{ padding: 8px; border-bottom: 1px solid #333; }}
        td:first-child {{ color: {APP_COLOR}; width: 300px; }}
    </style>
</head>
<body>
    <h1>{APP_NAME}</h1>
    <p class="label">This backend is protected by Pomerium. The identity information
    below was injected by the proxy -- this app has no authentication logic.</p>

    <div class="card">
        <h2>User Identity</h2>
        <table>
            <tr><td>Email</td><td>{email}</td></tr>
            <tr><td>User</td><td>{user}</td></tr>
            <tr><td>Groups</td><td>{groups}</td></tr>
        </table>
    </div>

    <div class="card">
        <h2>Pomerium Headers</h2>
        <table>
            {"".join(f'<tr><td>{k}</td><td style="word-break:break-all">{v}</td></tr>'
                     for k, v in identity_headers.items())}
        </table>
    </div>

    <div class="card">
        <h2>Decoded JWT Payload</h2>
        <pre>{json.dumps(jwt_payload, indent=2)}</pre>
    </div>

    <div class="card">
        <h2>All Request Headers</h2>
        <table>
            {"".join(f'<tr><td>{k}</td><td style="word-break:break-all">{v}</td></tr>'
                     for k, v in self.headers.items())}
        </table>
    </div>
</body>
</html>"""
        self.wfile.write(html.encode())

    def log_message(self, format, *args):
        pass  # Suppress default logging


if __name__ == "__main__":
    server = HTTPServer(("0.0.0.0", LISTEN_PORT), Handler)
    print(f"[{APP_NAME}] Listening on :{LISTEN_PORT}")
    server.serve_forever()
