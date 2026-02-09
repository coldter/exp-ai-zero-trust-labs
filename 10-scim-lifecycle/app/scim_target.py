"""
SCIM 2.0 Target Application

A Flask application that implements SCIM 2.0 /Users and /Groups endpoints.
Users and groups are stored in SQLite. This simulates a downstream application
that receives provisioning commands from an identity provider via SCIM.

Endpoints:
  GET    /scim/v2/Users              - List users (with filtering)
  POST   /scim/v2/Users              - Create a user
  GET    /scim/v2/Users/<id>         - Get a user
  PUT    /scim/v2/Users/<id>         - Replace a user
  PATCH  /scim/v2/Users/<id>         - Partial update a user
  DELETE /scim/v2/Users/<id>         - Delete a user
  GET    /scim/v2/Groups             - List groups
  POST   /scim/v2/Groups             - Create a group
  GET    /scim/v2/Groups/<id>        - Get a group
  PATCH  /scim/v2/Groups/<id>        - Update group membership
  DELETE /scim/v2/Groups/<id>        - Delete a group
  GET    /scim/v2/ServiceProviderConfig - SCIM service provider config
"""

import json
import os
import sqlite3
import uuid
from datetime import datetime, timezone
from functools import wraps

from flask import Flask, jsonify, request

app = Flask(__name__)

DB_PATH = os.environ.get("DATABASE_PATH", "/data/scim.db")
BEARER_TOKEN = os.environ.get("SCIM_BEARER_TOKEN", "scim-bridge-secret-token")


def get_db():
    """Get a database connection."""
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode=WAL")
    return conn


def init_db():
    """Initialize the database schema."""
    conn = get_db()
    conn.executescript("""
        CREATE TABLE IF NOT EXISTS users (
            id TEXT PRIMARY KEY,
            external_id TEXT,
            user_name TEXT UNIQUE NOT NULL,
            display_name TEXT,
            given_name TEXT,
            family_name TEXT,
            email TEXT,
            active INTEGER DEFAULT 1,
            created_at TEXT,
            updated_at TEXT
        );
        CREATE TABLE IF NOT EXISTS groups_ (
            id TEXT PRIMARY KEY,
            display_name TEXT UNIQUE NOT NULL,
            created_at TEXT,
            updated_at TEXT
        );
        CREATE TABLE IF NOT EXISTS group_members (
            group_id TEXT,
            user_id TEXT,
            PRIMARY KEY (group_id, user_id),
            FOREIGN KEY (group_id) REFERENCES groups_(id) ON DELETE CASCADE,
            FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
        );
        CREATE TABLE IF NOT EXISTS audit_log (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            timestamp TEXT,
            operation TEXT,
            resource_type TEXT,
            resource_id TEXT,
            details TEXT
        );
    """)
    conn.commit()
    conn.close()


def audit_log(operation, resource_type, resource_id, details=""):
    """Write to the audit log."""
    conn = get_db()
    conn.execute(
        "INSERT INTO audit_log (timestamp, operation, resource_type, resource_id, details) VALUES (?, ?, ?, ?, ?)",
        (datetime.now(timezone.utc).isoformat(), operation, resource_type, resource_id, details),
    )
    conn.commit()
    conn.close()


def require_auth(f):
    """Check Bearer token authentication."""
    @wraps(f)
    def decorated(*args, **kwargs):
        auth = request.headers.get("Authorization", "")
        if not auth.startswith("Bearer ") or auth[7:] != BEARER_TOKEN:
            return jsonify({
                "schemas": ["urn:ietf:params:scim:api:messages:2.0:Error"],
                "detail": "Authentication required",
                "status": "401",
            }), 401
        return f(*args, **kwargs)
    return decorated


def now_iso():
    return datetime.now(timezone.utc).isoformat()


def user_to_scim(row):
    """Convert a database row to SCIM User resource."""
    user = dict(row)
    # Get group memberships
    conn = get_db()
    groups = conn.execute(
        "SELECT g.id, g.display_name FROM groups_ g JOIN group_members gm ON g.id = gm.group_id WHERE gm.user_id = ?",
        (user["id"],),
    ).fetchall()
    conn.close()

    return {
        "schemas": ["urn:ietf:params:scim:schemas:core:2.0:User"],
        "id": user["id"],
        "externalId": user.get("external_id", ""),
        "userName": user["user_name"],
        "displayName": user.get("display_name", ""),
        "name": {
            "givenName": user.get("given_name", ""),
            "familyName": user.get("family_name", ""),
        },
        "emails": [{"value": user.get("email", ""), "primary": True}] if user.get("email") else [],
        "active": bool(user.get("active", 1)),
        "groups": [{"value": g["id"], "display": g["display_name"]} for g in groups],
        "meta": {
            "resourceType": "User",
            "created": user.get("created_at", ""),
            "lastModified": user.get("updated_at", ""),
        },
    }


def group_to_scim(row):
    """Convert a database row to SCIM Group resource."""
    group = dict(row)
    conn = get_db()
    members = conn.execute(
        "SELECT u.id, u.user_name FROM users u JOIN group_members gm ON u.id = gm.user_id WHERE gm.group_id = ?",
        (group["id"],),
    ).fetchall()
    conn.close()

    return {
        "schemas": ["urn:ietf:params:scim:schemas:core:2.0:Group"],
        "id": group["id"],
        "displayName": group["display_name"],
        "members": [{"value": m["id"], "display": m["user_name"]} for m in members],
        "meta": {
            "resourceType": "Group",
            "created": group.get("created_at", ""),
            "lastModified": group.get("updated_at", ""),
        },
    }


# ── SCIM /Users endpoints ─────────────────────────


@app.route("/scim/v2/Users", methods=["GET"])
@require_auth
def list_users():
    """List users with optional filtering."""
    conn = get_db()
    filter_param = request.args.get("filter", "")

    if filter_param and "userName eq" in filter_param:
        # Simple filter: userName eq "value"
        username = filter_param.split('"')[1] if '"' in filter_param else ""
        rows = conn.execute("SELECT * FROM users WHERE user_name = ?", (username,)).fetchall()
    else:
        rows = conn.execute("SELECT * FROM users").fetchall()

    conn.close()
    resources = [user_to_scim(r) for r in rows]
    return jsonify({
        "schemas": ["urn:ietf:params:scim:api:messages:2.0:ListResponse"],
        "totalResults": len(resources),
        "Resources": resources,
    })


@app.route("/scim/v2/Users", methods=["POST"])
@require_auth
def create_user():
    """Create a new user."""
    data = request.get_json()
    user_id = str(uuid.uuid4())
    ts = now_iso()

    name = data.get("name", {})
    emails = data.get("emails", [])
    email = emails[0].get("value", "") if emails else ""

    conn = get_db()
    try:
        conn.execute(
            "INSERT INTO users (id, external_id, user_name, display_name, given_name, family_name, email, active, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (
                user_id,
                data.get("externalId", ""),
                data["userName"],
                data.get("displayName", ""),
                name.get("givenName", ""),
                name.get("familyName", ""),
                email,
                1 if data.get("active", True) else 0,
                ts,
                ts,
            ),
        )
        conn.commit()
    except sqlite3.IntegrityError:
        conn.close()
        return jsonify({
            "schemas": ["urn:ietf:params:scim:api:messages:2.0:Error"],
            "detail": f"User '{data['userName']}' already exists",
            "status": "409",
        }), 409

    row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    conn.close()

    audit_log("CREATE", "User", user_id, data.get("userName", ""))
    return jsonify(user_to_scim(row)), 201


@app.route("/scim/v2/Users/<user_id>", methods=["GET"])
@require_auth
def get_user(user_id):
    """Get a specific user."""
    conn = get_db()
    row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    conn.close()

    if not row:
        return jsonify({
            "schemas": ["urn:ietf:params:scim:api:messages:2.0:Error"],
            "detail": "User not found",
            "status": "404",
        }), 404

    return jsonify(user_to_scim(row))


@app.route("/scim/v2/Users/<user_id>", methods=["PUT"])
@require_auth
def replace_user(user_id):
    """Replace a user (full update)."""
    data = request.get_json()
    ts = now_iso()
    name = data.get("name", {})
    emails = data.get("emails", [])
    email = emails[0].get("value", "") if emails else ""

    conn = get_db()
    conn.execute(
        "UPDATE users SET external_id=?, user_name=?, display_name=?, given_name=?, family_name=?, email=?, active=?, updated_at=? WHERE id=?",
        (
            data.get("externalId", ""),
            data.get("userName", ""),
            data.get("displayName", ""),
            name.get("givenName", ""),
            name.get("familyName", ""),
            email,
            1 if data.get("active", True) else 0,
            ts,
            user_id,
        ),
    )
    conn.commit()
    row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    conn.close()

    if not row:
        return jsonify({"detail": "User not found", "status": "404"}), 404

    audit_log("REPLACE", "User", user_id, data.get("userName", ""))
    return jsonify(user_to_scim(row))


@app.route("/scim/v2/Users/<user_id>", methods=["PATCH"])
@require_auth
def patch_user(user_id):
    """Partial update a user."""
    data = request.get_json()
    conn = get_db()
    row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    if not row:
        conn.close()
        return jsonify({"detail": "User not found", "status": "404"}), 404

    for op in data.get("Operations", []):
        operation = op.get("op", "").lower()
        path = op.get("path", "")
        value = op.get("value", "")

        if operation == "replace":
            if path == "active":
                conn.execute("UPDATE users SET active=?, updated_at=? WHERE id=?", (1 if value else 0, now_iso(), user_id))
            elif path == "userName":
                conn.execute("UPDATE users SET user_name=?, updated_at=? WHERE id=?", (value, now_iso(), user_id))
            elif path == "displayName":
                conn.execute("UPDATE users SET display_name=?, updated_at=? WHERE id=?", (value, now_iso(), user_id))
            elif path == "emails[type eq \"work\"].value" or path == "emails":
                email_val = value if isinstance(value, str) else (value[0].get("value", "") if isinstance(value, list) else "")
                conn.execute("UPDATE users SET email=?, updated_at=? WHERE id=?", (email_val, now_iso(), user_id))
            elif not path and isinstance(value, dict):
                # No path means replace at top level
                if "active" in value:
                    conn.execute("UPDATE users SET active=?, updated_at=? WHERE id=?", (1 if value["active"] else 0, now_iso(), user_id))

    conn.commit()
    row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    conn.close()

    audit_log("PATCH", "User", user_id, json.dumps(data.get("Operations", [])))
    return jsonify(user_to_scim(row))


@app.route("/scim/v2/Users/<user_id>", methods=["DELETE"])
@require_auth
def delete_user(user_id):
    """Delete a user."""
    conn = get_db()
    conn.execute("DELETE FROM group_members WHERE user_id = ?", (user_id,))
    conn.execute("DELETE FROM users WHERE id = ?", (user_id,))
    conn.commit()
    conn.close()

    audit_log("DELETE", "User", user_id, "")
    return "", 204


# ── SCIM /Groups endpoints ────────────────────────


@app.route("/scim/v2/Groups", methods=["GET"])
@require_auth
def list_groups():
    """List groups."""
    conn = get_db()
    filter_param = request.args.get("filter", "")

    if filter_param and "displayName eq" in filter_param:
        name = filter_param.split('"')[1] if '"' in filter_param else ""
        rows = conn.execute("SELECT * FROM groups_ WHERE display_name = ?", (name,)).fetchall()
    else:
        rows = conn.execute("SELECT * FROM groups_").fetchall()

    conn.close()
    resources = [group_to_scim(r) for r in rows]
    return jsonify({
        "schemas": ["urn:ietf:params:scim:api:messages:2.0:ListResponse"],
        "totalResults": len(resources),
        "Resources": resources,
    })


@app.route("/scim/v2/Groups", methods=["POST"])
@require_auth
def create_group():
    """Create a new group."""
    data = request.get_json()
    group_id = str(uuid.uuid4())
    ts = now_iso()

    conn = get_db()
    try:
        conn.execute(
            "INSERT INTO groups_ (id, display_name, created_at, updated_at) VALUES (?, ?, ?, ?)",
            (group_id, data["displayName"], ts, ts),
        )

        # Add members if provided
        for member in data.get("members", []):
            conn.execute(
                "INSERT OR IGNORE INTO group_members (group_id, user_id) VALUES (?, ?)",
                (group_id, member["value"]),
            )

        conn.commit()
    except sqlite3.IntegrityError:
        conn.close()
        return jsonify({
            "schemas": ["urn:ietf:params:scim:api:messages:2.0:Error"],
            "detail": f"Group '{data['displayName']}' already exists",
            "status": "409",
        }), 409

    row = conn.execute("SELECT * FROM groups_ WHERE id = ?", (group_id,)).fetchone()
    conn.close()

    audit_log("CREATE", "Group", group_id, data.get("displayName", ""))
    return jsonify(group_to_scim(row)), 201


@app.route("/scim/v2/Groups/<group_id>", methods=["GET"])
@require_auth
def get_group(group_id):
    """Get a specific group."""
    conn = get_db()
    row = conn.execute("SELECT * FROM groups_ WHERE id = ?", (group_id,)).fetchone()
    conn.close()

    if not row:
        return jsonify({"detail": "Group not found", "status": "404"}), 404

    return jsonify(group_to_scim(row))


@app.route("/scim/v2/Groups/<group_id>", methods=["PATCH"])
@require_auth
def patch_group(group_id):
    """Update group membership."""
    data = request.get_json()
    conn = get_db()

    for op in data.get("Operations", []):
        operation = op.get("op", "").lower()
        path = op.get("path", "")
        value = op.get("value", [])

        if operation == "add" and "members" in (path or "members"):
            members = value if isinstance(value, list) else [value]
            for m in members:
                member_id = m.get("value", m) if isinstance(m, dict) else m
                conn.execute(
                    "INSERT OR IGNORE INTO group_members (group_id, user_id) VALUES (?, ?)",
                    (group_id, member_id),
                )
        elif operation == "remove" and "members" in (path or ""):
            # path format: members[value eq "user-id"]
            if "[" in path:
                member_id = path.split('"')[1] if '"' in path else ""
                conn.execute("DELETE FROM group_members WHERE group_id = ? AND user_id = ?", (group_id, member_id))
            else:
                members = value if isinstance(value, list) else [value]
                for m in members:
                    member_id = m.get("value", m) if isinstance(m, dict) else m
                    conn.execute("DELETE FROM group_members WHERE group_id = ? AND user_id = ?", (group_id, member_id))

    conn.execute("UPDATE groups_ SET updated_at = ? WHERE id = ?", (now_iso(), group_id))
    conn.commit()

    row = conn.execute("SELECT * FROM groups_ WHERE id = ?", (group_id,)).fetchone()
    conn.close()

    audit_log("PATCH", "Group", group_id, json.dumps(data.get("Operations", [])))
    return jsonify(group_to_scim(row))


@app.route("/scim/v2/Groups/<group_id>", methods=["DELETE"])
@require_auth
def delete_group(group_id):
    """Delete a group."""
    conn = get_db()
    conn.execute("DELETE FROM group_members WHERE group_id = ?", (group_id,))
    conn.execute("DELETE FROM groups_ WHERE id = ?", (group_id,))
    conn.commit()
    conn.close()

    audit_log("DELETE", "Group", group_id, "")
    return "", 204


# ── SCIM Service Provider Config ──────────────────


@app.route("/scim/v2/ServiceProviderConfig", methods=["GET"])
def service_provider_config():
    """Return SCIM service provider configuration."""
    return jsonify({
        "schemas": ["urn:ietf:params:scim:schemas:core:2.0:ServiceProviderConfig"],
        "documentationUri": "https://tools.ietf.org/html/rfc7644",
        "patch": {"supported": True},
        "bulk": {"supported": False, "maxOperations": 0, "maxPayloadSize": 0},
        "filter": {"supported": True, "maxResults": 200},
        "changePassword": {"supported": False},
        "sort": {"supported": False},
        "etag": {"supported": False},
        "authenticationSchemes": [
            {
                "name": "Bearer",
                "description": "Bearer token authentication",
                "type": "oauthbearertoken",
                "primary": True,
            }
        ],
    })


# ── Audit log endpoint (non-SCIM, for lab use) ───


@app.route("/api/audit", methods=["GET"])
@require_auth
def get_audit_log():
    """Return the audit log."""
    conn = get_db()
    rows = conn.execute("SELECT * FROM audit_log ORDER BY id DESC LIMIT 100").fetchall()
    conn.close()
    return jsonify([dict(r) for r in rows])


# ── Health check ──────────────────────────────────


@app.route("/health", methods=["GET"])
def health():
    return jsonify({"status": "ok"})


if __name__ == "__main__":
    init_db()
    app.run(host="0.0.0.0", port=8001)
