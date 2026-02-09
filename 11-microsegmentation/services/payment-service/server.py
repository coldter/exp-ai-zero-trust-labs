"""
Payment Service - Handles payment operations.
This is a HIGH SENSITIVITY service -- in the real world,
it processes credit cards and financial transactions.
"""

import json
from http.server import HTTPServer, BaseHTTPRequestHandler

PAYMENTS = [
    {"id": 1, "amount": 99.99, "currency": "USD", "card_last4": "4242", "status": "completed"},
    {"id": 2, "amount": 249.00, "currency": "USD", "card_last4": "1234", "status": "pending"},
    {"id": 3, "amount": 15.50, "currency": "EUR", "card_last4": "5678", "status": "completed"},
]

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/health":
            data = {"service": "payment-service", "status": "healthy", "sensitivity": "HIGH"}
        else:
            data = {"service": "payment-service", "payments": PAYMENTS,
                    "warning": "This is sensitive financial data!"}
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps(data).encode())

    def log_message(self, format, *args):
        pass

if __name__ == "__main__":
    server = HTTPServer(("0.0.0.0", 8082), Handler)
    print("Payment service listening on :8082")
    server.serve_forever()
