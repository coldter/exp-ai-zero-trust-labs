"""Auth Server - Issues JWTs and logs auth events for incident response drills."""
import hashlib
import json
import logging
import os
import secrets
import sys
import time
from datetime import datetime, timezone
from http.server import HTTPServer, BaseHTTPRequestHandler

JWT_SECRET = os.environ.get("JWT_SECRET", "lab-secret")

# Users database (in-memory for the lab)
USERS = {
    "alice": {"password": "alice123", "role": "admin", "department": "engineering"},
    "bob": {"password": "bob123", "role": "developer", "department": "engineering"},
    "charlie": {"password": "charlie123", "role": "viewer", "department": "finance"},
    "svc-backup": {"password": "backup-svc-key", "role": "service", "department": "ops"},
    "svc-monitor": {"password": "monitor-svc-key", "role": "service", "department": "ops"},
}

# Active tokens (token -> user info)
ACTIVE_TOKENS = {}

# Configure structured logging
logging.basicConfig(stream=sys.stdout, level=logging.INFO, format="%(message)s")
logger = logging.getLogger("auth-server")


def log_event(event_type, **kwargs):
    """Emit a structured JSON log line."""
    entry = {
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "service": "auth-server",
        "event_type": event_type,
        **kwargs,
    }
    print(json.dumps(entry), flush=True)


def make_token(username, role):
    """Create a simple token (not real JWT for simplicity, but looks like one)."""
    payload = json.dumps({"sub": username, "role": role, "iat": int(time.time()), "exp": int(time.time()) + 3600})
    sig = hashlib.sha256((payload + JWT_SECRET).encode()).hexdigest()[:16]
    import base64
    token = base64.urlsafe_b64encode(payload.encode()).decode() + "." + sig
    return token


def verify_token(token):
    """Verify and decode a token."""
    if token in ACTIVE_TOKENS:
        info = ACTIVE_TOKENS[token]
        if info["exp"] > time.time():
            return info
    # Try to decode
    try:
        import base64
        parts = token.rsplit(".", 1)
        payload = json.loads(base64.urlsafe_b64decode(parts[0] + "=="))
        sig = hashlib.sha256((json.dumps(payload) + JWT_SECRET).encode()).hexdigest()[:16]
        if sig == parts[1] and payload["exp"] > time.time():
            return payload
    except Exception:
        pass
    return None


class AuthHandler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass  # Suppress default logging, we use structured logs

    def send_json(self, code, data):
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps(data).encode())

    def do_GET(self):
        if self.path == "/health":
            self.send_json(200, {"status": "healthy", "service": "auth-server"})
        elif self.path == "/auth/active-sessions":
            # List active sessions (for containment)
            sessions = [
                {"username": v.get("sub"), "role": v.get("role"), "issued": v.get("iat")}
                for v in ACTIVE_TOKENS.values()
                if v.get("exp", 0) > time.time()
            ]
            self.send_json(200, {"active_sessions": sessions, "count": len(sessions)})
        else:
            self.send_json(404, {"error": "not found"})

    def do_POST(self):
        content_length = int(self.headers.get("Content-Length", 0))
        body = self.rfile.read(content_length) if content_length > 0 else b"{}"

        try:
            data = json.loads(body)
        except json.JSONDecodeError:
            self.send_json(400, {"error": "invalid JSON"})
            return

        client_ip = self.client_address[0]

        if self.path == "/auth/login":
            username = data.get("username", "")
            password = data.get("password", "")

            if username in USERS and USERS[username]["password"] == password:
                token = make_token(username, USERS[username]["role"])
                ACTIVE_TOKENS[token] = {
                    "sub": username,
                    "role": USERS[username]["role"],
                    "department": USERS[username]["department"],
                    "iat": int(time.time()),
                    "exp": int(time.time()) + 3600,
                    "client_ip": client_ip,
                }
                log_event("auth_success", username=username, role=USERS[username]["role"],
                          client_ip=client_ip, token_hash=hashlib.sha256(token.encode()).hexdigest()[:12])
                self.send_json(200, {"token": token, "expires_in": 3600, "role": USERS[username]["role"]})
            else:
                log_event("auth_failure", username=username, client_ip=client_ip,
                          reason="invalid_credentials")
                self.send_json(401, {"error": "invalid credentials"})

        elif self.path == "/auth/revoke":
            token = data.get("token", "")
            auth_header = self.headers.get("Authorization", "")
            # Require admin token to revoke
            if auth_header.startswith("Bearer "):
                admin_token = auth_header[7:]
                admin_info = verify_token(admin_token)
                if admin_info and admin_info.get("role") == "admin":
                    if token in ACTIVE_TOKENS:
                        revoked_user = ACTIVE_TOKENS[token].get("sub", "unknown")
                        del ACTIVE_TOKENS[token]
                        log_event("token_revoked", revoked_user=revoked_user,
                                  revoked_by=admin_info.get("sub"), client_ip=client_ip)
                        self.send_json(200, {"status": "revoked", "user": revoked_user})
                    else:
                        self.send_json(404, {"error": "token not found"})
                else:
                    self.send_json(403, {"error": "admin access required"})
            else:
                self.send_json(401, {"error": "authorization required"})

        elif self.path == "/auth/revoke-user":
            username = data.get("username", "")
            auth_header = self.headers.get("Authorization", "")
            if auth_header.startswith("Bearer "):
                admin_token = auth_header[7:]
                admin_info = verify_token(admin_token)
                if admin_info and admin_info.get("role") == "admin":
                    revoked = 0
                    tokens_to_remove = [t for t, v in ACTIVE_TOKENS.items() if v.get("sub") == username]
                    for t in tokens_to_remove:
                        del ACTIVE_TOKENS[t]
                        revoked += 1
                    log_event("user_sessions_revoked", target_user=username,
                              revoked_by=admin_info.get("sub"), sessions_revoked=revoked,
                              client_ip=client_ip)
                    self.send_json(200, {"status": "revoked", "user": username, "sessions_revoked": revoked})
                else:
                    self.send_json(403, {"error": "admin access required"})
            else:
                self.send_json(401, {"error": "authorization required"})

        elif self.path == "/auth/verify":
            token = data.get("token", "")
            info = verify_token(token)
            if info:
                self.send_json(200, {"valid": True, "username": info.get("sub"), "role": info.get("role")})
            else:
                log_event("token_verify_failed", client_ip=client_ip,
                          token_hash=hashlib.sha256(token.encode()).hexdigest()[:12] if token else "empty")
                self.send_json(401, {"valid": False})
        else:
            self.send_json(404, {"error": "not found"})


if __name__ == "__main__":
    port = 8080
    server = HTTPServer(("0.0.0.0", port), AuthHandler)
    log_event("server_start", port=port, users=list(USERS.keys()))
    server.serve_forever()
