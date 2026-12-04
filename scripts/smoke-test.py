import json
import sys
import time
from pathlib import Path
from urllib.request import Request, build_opener, ProxyHandler
from urllib.error import HTTPError

BASE_URL = sys.argv[1].rstrip("/")
ENV_FILE = Path(sys.argv[2])

env = {}

for line in ENV_FILE.read_text().splitlines():
    if "=" in line and not line.startswith("#"):
        key, value = line.split("=", 1)
        env[key] = value

opener = build_opener(ProxyHandler({}))
passed = 0


def request(path, method="GET", payload=None, token=None):
    headers = {}

    if payload is not None:
        headers["Content-Type"] = "application/json"
        payload = json.dumps(payload).encode()

    if token:
        headers["Authorization"] = "Bearer " + token

    req = Request(
        BASE_URL + path,
        data=payload,
        headers=headers,
        method=method
    )

    try:
        with opener.open(req, timeout=10) as response:
            return response.status, response.read().decode()

    except HTTPError as error:
        return error.code, error.read().decode()


def check(name, condition):
    global passed

    if not condition:
        raise RuntimeError("FAIL: " + name)

    passed += 1
    print("PASS: " + name, flush=True)


def run_tests():
    # Wait for application readiness
    for attempt in range(30):
        try:
            status, body = request("/api/health")

            if status == 200:
                break

        except Exception:
            pass

        time.sleep(2)
    else:
        raise RuntimeError("Application readiness timeout")

    # Frontend
    status, body = request("/")

    check(
        "Frontend HTTP availability",
        status == 200 and "<html" in body.lower()
    )

    # Backend and database
    status, body = request("/api/health")
    data = json.loads(body)

    check(
        "Backend API health",
        status == 200 and data.get("ok") is True
    )

    check(
        "MySQL database connectivity",
        data.get("database") == "connected"
    )

    # Invalid credentials
    status, body = request(
        "/api/auth/login",
        "POST",
        {
            "username": "admin",
            "password": "invalid-ci-password"
        }
    )

    check("Invalid login rejected", status == 401)

    # Valid credentials
    status, body = request(
        "/api/auth/login",
        "POST",
        {
            "username": "admin",
            "password": env["ADMIN_PASSWORD"]
        }
    )

    data = json.loads(body)
    token = data.get("token")

    check(
        "Administrator login",
        status == 200 and bool(token)
    )

    # Protected endpoint
    status, body = request(
        "/api/auth/me",
        token=token
    )

    check("JWT authentication", status == 200)

    # Application endpoints
    endpoints = [
        "/api/dashboard/summary",
        "/api/incidents",
        "/api/inventory",
        "/api/volunteers",
        "/api/units",
        "/api/field-logs"
    ]

    for endpoint in endpoints:
        status, body = request(endpoint, token=token)

        check(
            "Authenticated endpoint " + endpoint,
            status == 200
        )

    # Socket.IO polling
    status, body = request(
        "/socket.io/?EIO=4&transport=polling"
    )

    check(
        "Socket.IO polling connection",
        status == 200 and body.startswith("0")
    )

    print(f"SUCCESS: {passed} smoke tests passed")


try:
    run_tests()

except Exception as error:
    print("TEST FAILED:", error)
    sys.exit(1)
