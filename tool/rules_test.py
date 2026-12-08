"""Security tests for firestore.rules against a local Firestore emulator.

    java -jar cloud-firestore-emulator-*.jar --host=127.0.0.1 --port=8089
    python tool/rules_test.py firestore.rules 8089

Everything stays on this machine; project id "demo-taha" is not a real project.
"""
import base64
import json
import sys
import time
import urllib.error
import urllib.request

RULES = sys.argv[1]
HOST = f"http://127.0.0.1:{sys.argv[2]}"
PROJECT = "demo-taha"
DOCS = f"{HOST}/v1/projects/{PROJECT}/databases/(default)/documents"


def token(uid):
    if uid == "owner-bypass":
        return "owner"
    now = int(time.time())
    claims = {
        "sub": uid, "user_id": uid, "aud": PROJECT, "iat": now, "exp": now + 3600,
        "auth_time": now, "iss": f"https://securetoken.google.com/{PROJECT}",
    }
    enc = lambda d: base64.urlsafe_b64encode(json.dumps(d).encode()).decode().rstrip("=")
    return f"{enc({'alg': 'none', 'typ': 'JWT'})}.{enc(claims)}."


def call(method, url, uid=None, body=None):
    req = urllib.request.Request(url, method=method)
    if uid:
        req.add_header("Authorization", f"Bearer {token(uid)}")
    data = None
    if body is not None:
        data = json.dumps(body).encode()
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, data, timeout=30) as res:
            return res.status
    except urllib.error.HTTPError as err:
        return err.code


def doc(fields):
    return {"fields": {k: {"stringValue": v} for k, v in fields.items()}}


def get(path, uid=None):
    return call("GET", f"{DOCS}/{path}", uid)


def put(path, fields, uid):
    return call("PATCH", f"{DOCS}/{path}", uid, doc(fields))


failures = 0


def check(label, got, allowed):
    global failures
    # 404 = the rules allowed the read, the document just does not exist.
    ok = (got in (200, 404)) if allowed else got == 403
    failures += not ok
    print(f"{'ok  ' if ok else 'FAIL'} {label} (HTTP {got})")


with open(RULES, encoding="utf-8") as f:
    content = f.read()
status = call("PUT", f"{HOST}/emulator/v1/projects/{PROJECT}:securityRules",
              body={"rules": {"files": [{"name": "firestore.rules", "content": content}]}})
assert status == 200, f"rules did not compile: HTTP {status}"
call("DELETE", f"{HOST}/emulator/v1/projects/{PROJECT}/databases/(default)/documents")

# Seed: one shop, its owner, one working employee, one deleted employee
# (deleting an employee removes the user document but the map stays).
ADMIN = "owner-bypass"
put("stores/shop/users/shop", {"role": "admin"}, ADMIN)
put("stores/shop/users/worker", {"role": "employee"}, ADMIN)
put("stores/shop/products/p1", {"purchasePrice": "secret"}, ADMIN)
for uid in ("worker", "fired"):
    put(f"user_store_map/{uid}", {"storeId": "shop", "role": "employee"}, ADMIN)
put("publicCatalog/shop/products/p1", {"name": "robe"}, ADMIN)

print("-- stranger with a fresh account")
check("may write own map (harmless)",
      put("user_store_map/stranger", {"storeId": "shop", "role": "employee"}, "stranger"), True)
check("cannot read shop products", get("stores/shop/products/p1", "stranger"), False)
check("cannot write shop products", put("stores/shop/products/p1", {"x": "1"}, "stranger"), False)
check("cannot add himself as shop user",
      put("stores/shop/users/stranger", {"role": "admin"}, "stranger"), False)
check("cannot read the staff", get("stores/shop/users/worker", "stranger"), False)

print("-- deleted employee")
check("cannot read shop products", get("stores/shop/products/p1", "fired"), False)
check("cannot restore his own account",
      put("stores/shop/users/fired", {"role": "employee"}, "fired"), False)
check("may look up own (missing) user document", get("stores/shop/users/fired", "fired"), True)

print("-- owner and working employee")
check("owner reads products", get("stores/shop/products/p1", "shop"), True)
check("owner writes products", put("stores/shop/products/p2", {"x": "1"}, "shop"), True)
check("employee reads own map", get("user_store_map/worker", "worker"), True)
check("employee reads own user document", get("stores/shop/users/worker", "worker"), True)
check("employee reads products", get("stores/shop/products/p1", "worker"), True)
check("employee records a sale", put("stores/shop/sales/s1", {"x": "1"}, "worker"), True)
check("public catalog stays public", get("publicCatalog/shop/products/p1"), True)

print("-- owner re-links the deleted employee")
check("existing map cannot be rewritten by the owner (app ignores this)",
      put("user_store_map/fired", {"storeId": "shop", "role": "employee"}, "shop"), False)
check("missing map can be created by the owner",
      put("user_store_map/lost", {"storeId": "shop", "role": "employee"}, "shop"), True)
check("owner restores the user document",
      put("stores/shop/users/fired", {"role": "employee"}, "shop"), True)
check("employee is back in", get("stores/shop/products/p1", "fired"), True)

print("-- web store designs (owner only)")
put("webStore/shop/looks/l1", {"name": "robe"}, ADMIN)
check("visitor reads a design", get("webStore/shop/looks/l1"), True)
check("visitor lists the designs", get("webStore/shop/looks"), True)
check("visitor reads the page title", get("webStore/shop/meta/settings"), True)
check("visitor cannot write a design",
      call("PATCH", f"{DOCS}/webStore/shop/looks/l1", None, doc({"name": "x"})), False)
check("stranger cannot write a design", put("webStore/shop/looks/l1", {"name": "x"}, "stranger"), False)
check("employee cannot write a design", put("webStore/shop/looks/l1", {"name": "x"}, "worker"), False)
check("employee cannot write the title", put("webStore/shop/meta/settings", {"title": "x"}, "worker"), False)
check("owner writes a design", put("webStore/shop/looks/l2", {"name": "x"}, "shop"), True)
check("owner writes the title", put("webStore/shop/meta/settings", {"title": "x"}, "shop"), True)
check("stranger cannot delete a design",
      call("DELETE", f"{DOCS}/webStore/shop/looks/l1", "stranger"), False)
check("owner deletes a design", call("DELETE", f"{DOCS}/webStore/shop/looks/l1", "shop"), True)

print(f"\n{failures} failure(s)")
sys.exit(1 if failures else 0)
