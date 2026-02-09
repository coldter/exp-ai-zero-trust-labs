"""
Sample Application: Vault Dynamic Secrets Demo
================================================
This app demonstrates the zero-trust secrets pattern:
  1. Authenticate to Vault using AppRole (no hardcoded secrets)
  2. Request dynamic PostgreSQL credentials (unique, short-lived)
  3. Connect to PostgreSQL and run a query
  4. Credentials auto-expire when the lease ends

Under 100 lines of application logic.
"""

import os
import time
import requests
import psycopg2
from flask import Flask, jsonify

app = Flask(__name__)

VAULT_ADDR = os.environ.get("VAULT_ADDR", "http://vault:8200")
PG_HOST = os.environ.get("POSTGRES_HOST", "postgres")
PG_PORT = os.environ.get("POSTGRES_PORT", "5432")
PG_DB = os.environ.get("POSTGRES_DB", "appdb")

def vault_login():
    """Authenticate to Vault using AppRole and return a client token."""
    role_id_file = os.environ.get("VAULT_ROLE_ID_FILE", "/tmp/role_id")
    secret_id_file = os.environ.get("VAULT_SECRET_ID_FILE", "/tmp/secret_id")
    try:
        with open(role_id_file) as f:
            role_id = f.read().strip()
        with open(secret_id_file) as f:
            secret_id = f.read().strip()
    except FileNotFoundError:
        return None

    resp = requests.post(f"{VAULT_ADDR}/v1/auth/approle/login", json={
        "role_id": role_id,
        "secret_id": secret_id,
    })
    resp.raise_for_status()
    return resp.json()["auth"]["client_token"]

def get_dynamic_db_creds(token):
    """Request dynamic PostgreSQL credentials from Vault."""
    resp = requests.get(
        f"{VAULT_ADDR}/v1/database/creds/app-role",
        headers={"X-Vault-Token": token},
    )
    resp.raise_for_status()
    data = resp.json()
    return data["data"]["username"], data["data"]["password"], data["lease_id"]

@app.route("/health")
def health():
    """Health check endpoint."""
    return jsonify({"status": "healthy", "vault": VAULT_ADDR})

@app.route("/db-test")
def db_test():
    """Get dynamic creds from Vault, connect to Postgres, run a query."""
    try:
        token = vault_login()
        if not token:
            return jsonify({"error": "AppRole credentials not configured yet"}), 503

        username, password, lease_id = get_dynamic_db_creds(token)
        conn = psycopg2.connect(
            host=PG_HOST, port=PG_PORT, dbname=PG_DB,
            user=username, password=password,
        )
        cur = conn.cursor()
        cur.execute("SELECT current_user, now();")
        row = cur.fetchone()
        cur.close()
        conn.close()

        return jsonify({
            "status": "success",
            "db_user": row[0],
            "server_time": str(row[1]),
            "lease_id": lease_id,
            "message": "Connected with dynamic credentials from Vault!",
        })
    except Exception as e:
        return jsonify({"error": str(e)}), 500

@app.route("/")
def index():
    return jsonify({
        "app": "Vault Dynamic Secrets Demo",
        "endpoints": ["/health", "/db-test"],
    })

if __name__ == "__main__":
    # Wait briefly for init scripts to complete
    time.sleep(3)
    app.run(host="0.0.0.0", port=5000)
