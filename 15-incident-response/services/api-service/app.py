"""API Service - REST API with token auth, logs access events for incident response drills."""
import hashlib
import json
import logging
import os
import sys
import time
from datetime import datetime, timezone
from http.server import HTTPServer, BaseHTTPRequestHandler
from urllib.parse import urlparse, parse_qs
import urllib.request

JWT_SECRET = os.environ.get("JWT_SECRET", "lab-secret")
DATABASE_URL = os.environ.get("DATABASE_URL", "")

logging.basicConfig(stream=sys.stdout, level=logging.INFO, format="%(message)s")

# Simulated data (to avoid hard Postgres dependency for basic drills)
SAMPLE_DATA = {
    "users": [
        {"id": 1, "name": "Alice Admin", "email": "alice@corp.local", "ssn": "***-**-1234"},
        {"id": 2, "name": "Bob Developer", "email": "bob@corp.local", "ssn": "***-**-5678"},
        {"id": 3, "name": "Charlie Viewer", "email": "charlie@corp.local", "ssn": "***-**-9012"},
    ],
    "orders": [
        {"id": 101, "customer": "alice", "amount": 5000, "status": "completed"},
        {"id": 102, "customer": "bob", "amount": 12000, "status": "pending"},
        {"id": 103, "customer": "charlie", "amount": 300, "status": "completed"},
    ],
    "secrets": [
        {"id": 1, "name": "db-password", "value": "REDACTED", "owner": "ops"},
        {"id": 2, "name": "api-key", "value": "REDACTED", "owner": "engineering"},
    ],
    "audit": [],
}

# Track access patterns per user for anomaly detection
ACCESS_PATTERNS = {}


def log_event(event_type, **kwargs):
    entry = {
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "service": "api-service",
        "event_type": event_type,
        **kwargs,
    }
    print(json.dumps(entry), flush=True)


def verify_token(token):
    """Verify token by calling auth server or local decode."""
    try:
        import base64
        parts = token.rsplit(".", 1)
        payload = json.loads(base64.urlsafe_b64decode(parts[0] + "=="))
        sig = hashlib.sha256((json.dumps(payload) + JWT_SECRET).encode()).hexdigest()[:16]
        if sig == parts[1] and payload.get("exp", 0) > time.time():
            return payload
    except Exception:
        pass
    return None


def track_access(username, endpoint, client_ip):
    """Track access patterns for anomaly detection."""
    if username not in ACCESS_PATTERNS:
        ACCESS_PATTERNS[username] = {"requests": [], "endpoints": set()}
    now = time.time()
    ACCESS_PATTERNS[username]["requests"].append(now)
    ACCESS_PATTERNS[username]["endpoints"].add(endpoint)
    # Keep only last 5 minutes
    ACCESS_PATTERNS[username]["requests"] = [
        t for t in ACCESS_PATTERNS[username]["requests"] if now - t < 300
    ]
    # Check for anomalies
    recent_count = len(ACCESS_PATTERNS[username]["requests"])
    if recent_count > 20:
        log_event("anomaly_detected", anomaly_type="high_request_rate",
                  username=username, requests_5min=recent_count, client_ip=client_ip)
    unique_endpoints = len(ACCESS_PATTERNS[username]["endpoints"])
    if unique_endpoints > 4:
        log_event("anomaly_detected", anomaly_type="endpoint_enumeration",
                  username=username, unique_endpoints=unique_endpoints, client_ip=client_ip)


class APIHandler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass

    def send_json(self, code, data):
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps(data).encode())

    def get_auth(self):
        auth = self.headers.get("Authorization", "")
        if auth.startswith("Bearer "):
            token = auth[7:]
            info = verify_token(token)
            if info:
                return info, token
        return None, None

    def do_GET(self):
        parsed = urlparse(self.path)
        path = parsed.path
        params = parse_qs(parsed.query)
        client_ip = self.client_address[0]

        if path == "/health":
            self.send_json(200, {"status": "healthy", "service": "api-service"})
            return

        # All other endpoints require auth
        user_info, token = self.get_auth()
        if not user_info:
            log_event("access_denied", path=path, client_ip=client_ip, reason="no_valid_token")
            self.send_json(401, {"error": "authorization required"})
            return

        username = user_info.get("sub", "unknown")
        role = user_info.get("role", "unknown")
        track_access(username, path, client_ip)

        if path == "/api/users":
            limit = int(params.get("limit", ["10"])[0])
            log_event("data_access", username=username, role=role, resource="users",
                      records_requested=limit, client_ip=client_ip)
            self.send_json(200, {"data": SAMPLE_DATA["users"][:limit], "total": len(SAMPLE_DATA["users"])})

        elif path == "/api/orders":
            limit = int(params.get("limit", ["10"])[0])
            log_event("data_access", username=username, role=role, resource="orders",
                      records_requested=limit, client_ip=client_ip)
            self.send_json(200, {"data": SAMPLE_DATA["orders"][:limit], "total": len(SAMPLE_DATA["orders"])})

        elif path == "/api/secrets":
            if role not in ("admin", "service"):
                log_event("access_denied", username=username, role=role, resource="secrets",
                          client_ip=client_ip, reason="insufficient_privileges")
                self.send_json(403, {"error": "admin access required"})
                return
            log_event("data_access", username=username, role=role, resource="secrets",
                      records_requested="all", client_ip=client_ip, sensitivity="HIGH")
            self.send_json(200, {"data": SAMPLE_DATA["secrets"]})

        elif path == "/api/bulk-export":
            if role != "admin":
                log_event("access_denied", username=username, role=role, resource="bulk-export",
                          client_ip=client_ip, reason="insufficient_privileges")
                self.send_json(403, {"error": "admin access required"})
                return
            log_event("data_access", username=username, role=role, resource="bulk-export",
                      records_requested="ALL", client_ip=client_ip, sensitivity="CRITICAL",
                      alert="bulk_data_export")
            all_data = {k: v for k, v in SAMPLE_DATA.items() if k != "audit"}
            self.send_json(200, {"data": all_data})

        elif path == "/api/admin/config":
            if role != "admin":
                log_event("access_denied", username=username, role=role, resource="admin-config",
                          client_ip=client_ip, reason="insufficient_privileges")
                self.send_json(403, {"error": "admin access required"})
                return
            log_event("data_access", username=username, role=role, resource="admin-config",
                      client_ip=client_ip, sensitivity="HIGH")
            self.send_json(200, {"config": {"debug": False, "rate_limit": 100, "db_pool_size": 5}})

        elif path == "/api/me":
            log_event("data_access", username=username, role=role, resource="profile", client_ip=client_ip)
            self.send_json(200, {"username": username, "role": role})

        else:
            log_event("access_attempt", username=username, role=role, path=path,
                      client_ip=client_ip, result="not_found")
            self.send_json(404, {"error": "not found"})


if __name__ == "__main__":
    port = 8081
    server = HTTPServer(("0.0.0.0", port), APIHandler)
    log_event("server_start", port=port)
    server.serve_forever()
