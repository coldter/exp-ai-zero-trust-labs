"""
Minimal Flask app demonstrating OIDC Authorization Code Flow with PKCE.

This app authenticates users against Keycloak and displays their identity
information, including decoded JWT tokens.
"""

import base64
import hashlib
import json
import os
import secrets

import jwt
import requests
from flask import Flask, redirect, request, session, url_for, render_template_string

app = Flask(__name__)
app.secret_key = os.environ.get("FLASK_SECRET_KEY", "dev-secret-key")

# Keycloak configuration
KC_URL = os.environ.get("KEYCLOAK_URL", "http://keycloak:8080")
KC_EXTERNAL = os.environ.get("KEYCLOAK_EXTERNAL_URL", "http://localhost:8080")
KC_REALM = os.environ.get("KEYCLOAK_REALM", "zero-trust")
CLIENT_ID = os.environ.get("OIDC_CLIENT_ID", "flask-app")
CLIENT_SECRET = os.environ.get("OIDC_CLIENT_SECRET", "flask-app-secret")

# OIDC endpoints (internal for server-to-server, external for browser redirects)
AUTH_URL = f"{KC_EXTERNAL}/realms/{KC_REALM}/protocol/openid-connect/auth"
TOKEN_URL = f"{KC_URL}/realms/{KC_REALM}/protocol/openid-connect/token"
USERINFO_URL = f"{KC_URL}/realms/{KC_REALM}/protocol/openid-connect/userinfo"
LOGOUT_URL = f"{KC_EXTERNAL}/realms/{KC_REALM}/protocol/openid-connect/logout"

TEMPLATE = """
<!DOCTYPE html>
<html>
<head><title>Flask OIDC Demo</title>
<style>
  body { font-family: monospace; max-width: 900px; margin: 40px auto; padding: 0 20px; background: #1a1a2e; color: #eee; }
  h1 { color: #0f3460; background: #e94560; padding: 10px; }
  h2 { color: #e94560; }
  pre { background: #16213e; padding: 15px; overflow-x: auto; border: 1px solid #0f3460; border-radius: 4px; }
  a { color: #e94560; }
  .info { background: #16213e; padding: 15px; margin: 10px 0; border-left: 4px solid #e94560; }
</style></head>
<body>
  <h1>Zero Trust Lab 02: OIDC Demo</h1>
  {% if user %}
    <div class="info">
      <strong>Logged in as:</strong> {{ user.get('preferred_username', 'unknown') }}<br>
      <strong>Email:</strong> {{ user.get('email', 'N/A') }}<br>
      <strong>Groups:</strong> {{ user.get('groups', []) | join(', ') }}<br>
      <strong>Roles:</strong> {{ user.get('realm_roles', []) | join(', ') }}
    </div>
    <h2>ID Token (decoded)</h2>
    <pre>{{ id_token_decoded }}</pre>
    <h2>Access Token (decoded)</h2>
    <pre>{{ access_token_decoded }}</pre>
    <h2>Raw Access Token</h2>
    <pre style="word-break:break-all;">{{ access_token_raw }}</pre>
    <p><a href="/logout">Logout</a> | <a href="/api/userinfo">API: /api/userinfo</a></p>
  {% else %}
    <div class="info">
      <p>This app demonstrates OIDC Authorization Code Flow with PKCE.</p>
      <p>Click Login to authenticate with Keycloak.</p>
    </div>
    <p><a href="/login">Login with Keycloak</a></p>
  {% endif %}
</body></html>
"""


def decode_token_payload(token):
    """Decode a JWT without verification (for display purposes)."""
    try:
        payload = jwt.decode(token, options={"verify_signature": False})
        return json.dumps(payload, indent=2)
    except Exception as e:
        return f"Error decoding token: {e}"


@app.route("/")
def index():
    user = session.get("user")
    return render_template_string(
        TEMPLATE,
        user=user,
        id_token_decoded=session.get("id_token_decoded", ""),
        access_token_decoded=session.get("access_token_decoded", ""),
        access_token_raw=session.get("access_token", ""),
    )


@app.route("/login")
def login():
    # Generate PKCE code verifier and challenge
    code_verifier = secrets.token_urlsafe(64)
    code_challenge = (
        base64.urlsafe_b64encode(hashlib.sha256(code_verifier.encode()).digest())
        .rstrip(b"=")
        .decode()
    )
    state = secrets.token_urlsafe(32)

    session["code_verifier"] = code_verifier
    session["oauth_state"] = state

    params = {
        "response_type": "code",
        "client_id": CLIENT_ID,
        "redirect_uri": url_for("callback", _external=True),
        "scope": "openid profile email",
        "state": state,
        "code_challenge": code_challenge,
        "code_challenge_method": "S256",
    }
    auth_redirect = AUTH_URL + "?" + "&".join(f"{k}={v}" for k, v in params.items())
    return redirect(auth_redirect)


@app.route("/callback")
def callback():
    code = request.args.get("code")
    state = request.args.get("state")

    if not code or state != session.get("oauth_state"):
        return "Invalid callback: missing code or state mismatch", 400

    # Exchange authorization code for tokens (with PKCE verifier)
    token_data = {
        "grant_type": "authorization_code",
        "client_id": CLIENT_ID,
        "client_secret": CLIENT_SECRET,
        "code": code,
        "redirect_uri": url_for("callback", _external=True),
        "code_verifier": session.pop("code_verifier"),
    }

    resp = requests.post(TOKEN_URL, data=token_data, timeout=10)
    if resp.status_code != 200:
        return f"Token exchange failed: {resp.text}", 400

    tokens = resp.json()

    # Decode tokens for display
    id_token = tokens.get("id_token", "")
    access_token = tokens.get("access_token", "")

    id_decoded = decode_token_payload(id_token)
    access_decoded = decode_token_payload(access_token)
    user_info = json.loads(access_decoded) if access_decoded else {}

    session["user"] = user_info
    session["access_token"] = access_token
    session["refresh_token"] = tokens.get("refresh_token", "")
    session["id_token_decoded"] = id_decoded
    session["access_token_decoded"] = access_decoded

    session.pop("oauth_state", None)
    return redirect(url_for("index"))


@app.route("/api/userinfo")
def api_userinfo():
    """Protected API endpoint: returns user info from the access token."""
    auth_header = request.headers.get("Authorization", "")
    token = session.get("access_token") or auth_header.replace("Bearer ", "")

    if not token:
        return {"error": "No access token. Please login first."}, 401

    # Validate token by calling Keycloak's userinfo endpoint
    resp = requests.get(
        USERINFO_URL,
        headers={"Authorization": f"Bearer {token}"},
        timeout=10,
    )
    if resp.status_code != 200:
        return {"error": "Invalid or expired token", "status": resp.status_code}, 401

    return resp.json()


@app.route("/logout")
def logout():
    session.clear()
    return redirect(LOGOUT_URL + f"?redirect_uri=http://localhost:5000/&client_id={CLIENT_ID}")


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000, debug=True)
