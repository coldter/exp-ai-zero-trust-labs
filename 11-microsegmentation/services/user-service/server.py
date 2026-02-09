"""
User Service - Handles user operations.
Simple HTTP server for the microsegmentation demo.
"""

import json
from http.server import HTTPServer, BaseHTTPRequestHandler

USERS = [
    {"id": 1, "name": "Alice", "email": "alice@example.com", "role": "admin"},
    {"id": 2, "name": "Bob", "email": "bob@example.com", "role": "developer"},
    {"id": 3, "name": "Carol", "email": "carol@example.com", "role": "viewer"},
]

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/health":
            data = {"service": "user-service", "status": "healthy"}
        else:
            data = {"service": "user-service", "users": USERS}
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps(data).encode())

    def log_message(self, format, *args):
        pass  # Suppress access logs for cleanliness

if __name__ == "__main__":
    server = HTTPServer(("0.0.0.0", 8081), Handler)
    print("User service listening on :8081")
    server.serve_forever()
