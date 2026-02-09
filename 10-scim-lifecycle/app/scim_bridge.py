"""
SCIM Bridge Service

Polls Keycloak Admin REST API for user and group changes, then pushes
those changes to the target application via SCIM 2.0.

This bridge exists because Keycloak open-source does not have a built-in
SCIM client. In production, you might use a commercial IdP with native
SCIM support, or a dedicated SCIM gateway.

Features:
- Polls Keycloak for users and groups
- Creates/updates/deactivates users in target app via SCIM
- Syncs group membership
- Provides a REST API for manual sync triggers and status
- Logs all sync operations
"""

import json
import logging
import os
import threading
import time
from datetime import datetime, timezone

import requests
from flask import Flask, jsonify, request

app = Flask(__name__)
logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
log = logging.getLogger("scim-bridge")

# Configuration
KC_URL = os.environ.get("KEYCLOAK_URL", "http://keycloak:8080")
KC_REALM = os.environ.get("KEYCLOAK_REALM", "zero-trust")
KC_ADMIN_USER = os.environ.get("KEYCLOAK_ADMIN_USER", "admin")
KC_ADMIN_PASS = os.environ.get("KEYCLOAK_ADMIN_PASSWORD", "admin")
SCIM_URL = os.environ.get("SCIM_TARGET_URL", "http://scim-target-app:8001/scim/v2")
SCIM_TOKEN = os.environ.get("SCIM_BEARER_TOKEN", "scim-bridge-secret-token")
SYNC_INTERVAL = int(os.environ.get("SYNC_INTERVAL_SECONDS", "30"))

# State
sync_log = []
last_sync = None
sync_running = False
user_id_map = {}  # keycloak_id -> scim_id mapping
group_id_map = {}  # keycloak_id -> scim_id mapping


def get_keycloak_admin_token():
    """Get an admin access token from Keycloak."""
    resp = requests.post(
        f"{KC_URL}/realms/master/protocol/openid-connect/token",
        data={
            "grant_type": "password",
            "client_id": "admin-cli",
            "username": KC_ADMIN_USER,
            "password": KC_ADMIN_PASS,
        },
        timeout=10,
    )
    resp.raise_for_status()
    return resp.json()["access_token"]


def kc_get(path, token):
    """GET from Keycloak Admin API."""
    resp = requests.get(
        f"{KC_URL}/admin/realms/{KC_REALM}{path}",
        headers={"Authorization": f"Bearer {token}"},
        timeout=10,
    )
    resp.raise_for_status()
    return resp.json()


def scim_request(method, path, data=None):
    """Make a SCIM request to the target app."""
    headers = {
        "Authorization": f"Bearer {SCIM_TOKEN}",
        "Content-Type": "application/scim+json",
    }
    url = f"{SCIM_URL}{path}"
    resp = requests.request(method, url, headers=headers, json=data, timeout=10)
    return resp


def log_sync(operation, resource_type, name, status, detail=""):
    """Record a sync operation."""
    entry = {
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "operation": operation,
        "resource_type": resource_type,
        "name": name,
        "status": status,
        "detail": detail,
    }
    sync_log.append(entry)
    # Keep last 500 entries
    if len(sync_log) > 500:
        sync_log.pop(0)
    level = logging.INFO if status == "success" else logging.ERROR
    log.log(level, f"{operation} {resource_type} '{name}': {status} {detail}")


def sync_groups(token):
    """Sync groups from Keycloak to target app."""
    global group_id_map

    kc_groups = kc_get("/groups", token)

    # Get existing groups in target
    resp = scim_request("GET", "/Groups")
    existing = {}
    if resp.status_code == 200:
        for g in resp.json().get("Resources", []):
            existing[g["displayName"]] = g["id"]

    for group in kc_groups:
        name = group["name"]
        kc_id = group["id"]

        if name in existing:
            group_id_map[kc_id] = existing[name]
            log_sync("SKIP", "Group", name, "success", "already exists")
        else:
            # Create group
            scim_group = {
                "schemas": ["urn:ietf:params:scim:schemas:core:2.0:Group"],
                "displayName": name,
            }
            resp = scim_request("POST", "/Groups", scim_group)
            if resp.status_code == 201:
                group_id_map[kc_id] = resp.json()["id"]
                log_sync("CREATE", "Group", name, "success")
            elif resp.status_code == 409:
                # Conflict - group exists, get its ID
                resp2 = scim_request("GET", f"/Groups?filter=displayName eq \"{name}\"")
                if resp2.status_code == 200 and resp2.json().get("Resources"):
                    group_id_map[kc_id] = resp2.json()["Resources"][0]["id"]
                log_sync("SKIP", "Group", name, "success", "conflict resolved")
            else:
                log_sync("CREATE", "Group", name, "error", resp.text)


def sync_users(token):
    """Sync users from Keycloak to target app."""
    global user_id_map

    kc_users = kc_get("/users", token)

    # Get existing users in target
    resp = scim_request("GET", "/Users")
    existing = {}
    if resp.status_code == 200:
        for u in resp.json().get("Resources", []):
            existing[u["userName"]] = u

    for user in kc_users:
        username = user.get("username", "")
        kc_id = user["id"]

        # Skip service accounts
        if username.startswith("service-account-"):
            continue

        # Build SCIM user payload
        scim_user = {
            "schemas": ["urn:ietf:params:scim:schemas:core:2.0:User"],
            "externalId": kc_id,
            "userName": username,
            "displayName": f"{user.get('firstName', '')} {user.get('lastName', '')}".strip(),
            "name": {
                "givenName": user.get("firstName", ""),
                "familyName": user.get("lastName", ""),
            },
            "emails": [{"value": user.get("email", ""), "primary": True}] if user.get("email") else [],
            "active": user.get("enabled", True),
        }

        if username in existing:
            # User exists - update
            scim_id = existing[username]["id"]
            user_id_map[kc_id] = scim_id

            # Check if update is needed
            ex = existing[username]
            needs_update = (
                ex.get("active") != scim_user["active"]
                or ex.get("displayName", "") != scim_user["displayName"]
                or (ex.get("emails", [{}])[0].get("value", "") if ex.get("emails") else "") != (scim_user["emails"][0]["value"] if scim_user["emails"] else "")
            )

            if needs_update:
                resp = scim_request("PUT", f"/Users/{scim_id}", scim_user)
                if resp.status_code == 200:
                    log_sync("UPDATE", "User", username, "success")
                else:
                    log_sync("UPDATE", "User", username, "error", resp.text)
            else:
                log_sync("SKIP", "User", username, "success", "no changes")
        else:
            # Create user
            resp = scim_request("POST", "/Users", scim_user)
            if resp.status_code == 201:
                user_id_map[kc_id] = resp.json()["id"]
                log_sync("CREATE", "User", username, "success")
            elif resp.status_code == 409:
                log_sync("SKIP", "User", username, "success", "conflict - already exists")
            else:
                log_sync("CREATE", "User", username, "error", resp.text)


def sync_group_memberships(token):
    """Sync group memberships from Keycloak to target app."""
    for kc_group_id, scim_group_id in group_id_map.items():
        # Get members from Keycloak
        try:
            kc_members = kc_get(f"/groups/{kc_group_id}/members", token)
        except Exception:
            continue

        # Get current group from SCIM target
        resp = scim_request("GET", f"/Groups/{scim_group_id}")
        if resp.status_code != 200:
            continue

        current_members = {m["value"] for m in resp.json().get("members", [])}
        desired_members = set()
        for m in kc_members:
            scim_uid = user_id_map.get(m["id"])
            if scim_uid:
                desired_members.add(scim_uid)

        # Add missing members
        to_add = desired_members - current_members
        if to_add:
            ops = [{"op": "add", "path": "members", "value": [{"value": uid} for uid in to_add]}]
            resp = scim_request("PATCH", f"/Groups/{scim_group_id}", {
                "schemas": ["urn:ietf:params:scim:api:messages:2.0:PatchOp"],
                "Operations": ops,
            })
            group_name = resp.json().get("displayName", scim_group_id) if resp.status_code == 200 else scim_group_id
            if resp.status_code == 200:
                log_sync("ADD_MEMBERS", "Group", group_name, "success", f"added {len(to_add)} members")

        # Remove extra members
        to_remove = current_members - desired_members
        for uid in to_remove:
            ops = [{"op": "remove", "path": f"members[value eq \"{uid}\"]"}]
            resp = scim_request("PATCH", f"/Groups/{scim_group_id}", {
                "schemas": ["urn:ietf:params:scim:api:messages:2.0:PatchOp"],
                "Operations": ops,
            })
            if resp.status_code == 200:
                log_sync("REMOVE_MEMBER", "Group", scim_group_id, "success", f"removed {uid}")


def run_sync():
    """Execute a full sync cycle."""
    global last_sync, sync_running

    if sync_running:
        log.warning("Sync already in progress, skipping")
        return {"status": "skipped", "reason": "sync already in progress"}

    sync_running = True
    start = time.time()

    try:
        token = get_keycloak_admin_token()

        # Phase 1: Sync groups
        sync_groups(token)

        # Phase 2: Sync users
        sync_users(token)

        # Phase 3: Sync group memberships
        sync_group_memberships(token)

        elapsed = time.time() - start
        last_sync = datetime.now(timezone.utc).isoformat()
        log.info(f"Sync completed in {elapsed:.2f}s")
        return {"status": "success", "elapsed_seconds": round(elapsed, 2)}

    except requests.exceptions.ConnectionError as e:
        log.error(f"Sync failed: connection error - {e}")
        return {"status": "error", "detail": f"connection error: {e}"}
    except Exception as e:
        log.error(f"Sync failed: {e}")
        return {"status": "error", "detail": str(e)}
    finally:
        sync_running = False


def background_sync():
    """Background thread that periodically syncs."""
    # Wait for services to be ready
    time.sleep(10)
    log.info(f"Starting background sync (interval: {SYNC_INTERVAL}s)")

    while True:
        run_sync()
        time.sleep(SYNC_INTERVAL)


# ── API Endpoints ─────────────────────────────────


@app.route("/api/sync", methods=["POST"])
def trigger_sync():
    """Manually trigger a sync."""
    result = run_sync()
    return jsonify(result)


@app.route("/api/sync/log", methods=["GET"])
def get_sync_log():
    """Get recent sync log entries."""
    limit = request.args.get("limit", 50, type=int)
    return jsonify(sync_log[-limit:])


@app.route("/api/status", methods=["GET"])
def status():
    """Get bridge status."""
    return jsonify({
        "status": "running",
        "last_sync": last_sync,
        "sync_running": sync_running,
        "sync_interval_seconds": SYNC_INTERVAL,
        "keycloak_url": KC_URL,
        "scim_target_url": SCIM_URL,
        "users_mapped": len(user_id_map),
        "groups_mapped": len(group_id_map),
        "log_entries": len(sync_log),
    })


@app.route("/api/mappings", methods=["GET"])
def get_mappings():
    """Get current ID mappings (Keycloak -> SCIM)."""
    return jsonify({
        "users": user_id_map,
        "groups": group_id_map,
    })


@app.route("/health", methods=["GET"])
def health():
    return jsonify({"status": "ok"})


if __name__ == "__main__":
    # Start background sync thread
    sync_thread = threading.Thread(target=background_sync, daemon=True)
    sync_thread.start()

    app.run(host="0.0.0.0", port=8000)
