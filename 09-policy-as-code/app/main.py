"""
Sample API: OPA-Protected Resource Server
==========================================
Every API request is checked against OPA before proceeding.
The app itself contains NO authorization logic -- OPA decides.

Endpoints:
  GET  /api/documents   - List documents (requires read)
  POST /api/documents   - Create document (requires create)
  DELETE /api/documents  - Delete document (requires delete)

Headers:
  X-User:   username
  X-Role:   user role (admin, developer, viewer)
  X-Action: override action (optional, defaults from HTTP method)
"""

import os
import requests
from flask import Flask, request, jsonify

app = Flask(__name__)
OPA_URL = os.environ.get("OPA_URL", "http://opa:8181")

# Map HTTP methods to actions
METHOD_TO_ACTION = {
    "GET": "read",
    "POST": "create",
    "PUT": "update",
    "DELETE": "delete",
}

# Simulated document store
DOCUMENTS = [
    {"id": 1, "title": "Zero Trust Architecture Guide", "author": "alice"},
    {"id": 2, "title": "Network Segmentation Plan", "author": "bob"},
    {"id": 3, "title": "Incident Response Playbook", "author": "carol"},
]


def check_opa(user, role, action, resource):
    """Ask OPA if this request is allowed."""
    opa_input = {
        "input": {
            "user": user,
            "role": role,
            "action": action,
            "resource": resource,
        }
    }
    try:
        resp = requests.post(f"{OPA_URL}/v1/data/authz/allow", json=opa_input, timeout=2)
        resp.raise_for_status()
        result = resp.json()
        return result.get("result", False)
    except Exception as e:
        app.logger.error(f"OPA check failed: {e}")
        return False  # Fail closed: if OPA is unreachable, deny access


@app.route("/api/documents", methods=["GET", "POST", "PUT", "DELETE"])
def documents():
    user = request.headers.get("X-User", "anonymous")
    role = request.headers.get("X-Role", "viewer")
    action = request.headers.get("X-Action", METHOD_TO_ACTION.get(request.method, "read"))

    allowed = check_opa(user, role, action, "documents")

    if not allowed:
        return jsonify({
            "error": "Access denied by policy",
            "user": user,
            "role": role,
            "action": action,
            "resource": "documents",
            "policy_engine": "OPA",
        }), 403

    # Request is allowed by OPA
    if request.method == "GET":
        return jsonify({"documents": DOCUMENTS, "policy": "allowed by OPA"})
    elif request.method == "POST":
        return jsonify({"message": "Document created (simulated)", "policy": "allowed by OPA"})
    elif request.method == "DELETE":
        return jsonify({"message": "Document deleted (simulated)", "policy": "allowed by OPA"})
    else:
        return jsonify({"message": "Operation completed", "policy": "allowed by OPA"})


@app.route("/health")
def health():
    return jsonify({"status": "healthy", "opa_url": OPA_URL})


@app.route("/")
def index():
    return jsonify({
        "app": "OPA-Protected API",
        "endpoints": ["/api/documents", "/health"],
        "headers": ["X-User", "X-Role", "X-Action"],
    })


if __name__ == "__main__":
    port = int(os.environ.get("FLASK_PORT", 8080))
    app.run(host="0.0.0.0", port=port)
