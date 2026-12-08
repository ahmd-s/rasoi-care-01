"""Referral program: a customer's code, applied by a new customer, pays the
referrer 300 Care Coins (₹300) once the new customer's visit is Completed."""
import database
from conftest import register_and_login, auth_headers, mock_firebase_claims


def _coins(email):
    conn = database.get_db()
    n = conn.execute("SELECT coins_balance FROM users WHERE email = ?", (email,)).fetchone()[0]
    conn.close()
    return n


def _complete_visit(client, monkeypatch, user):
    mock_firebase_claims(monkeypatch, uid="tech-ref", email="tech-ref@example.com",
                         email_verified=True, name="Ref Tech")
    tech = client.post("/api/technician/bootstrap",
                       json={"name": "Ref Tech", "category": "RasoiSpark", "area": "Test Area"},
                       headers=auth_headers("x")).get_json()
    conn = database.get_db()
    conn.execute("UPDATE technicians SET verified = 1, online = 1 WHERE id = ?", (tech["id"],))
    conn.commit(); conn.close()
    sid = client.get("/api/services").get_json()[0]["id"]
    b = client.post("/api/bookings", json={"service_id": sid}, headers=auth_headers(user["token"])).get_json()
    x = auth_headers("x")
    assert client.patch(f"/api/bookings/{b['id']}/claim", json={}, headers=x).status_code == 200
    assert client.patch(f"/api/bookings/{b['id']}/advance", json={}, headers=x).status_code == 200
    d = client.get(f"/api/bookings/{b['id']}", headers=auth_headers(user["token"])).get_json()
    assert client.patch(f"/api/bookings/{b['id']}/advance", json={"startCode": d["startCode"]}, headers=x).status_code == 200
    for kind in ("before", "after"):
        assert client.patch(f"/api/bookings/{b['id']}/photo", json={"kind": kind, "dataBase64": "cGhvdG8="}, headers=x).status_code == 200
    assert client.patch(f"/api/technician/bookings/{b['id']}/checklist", json={"done": [0, 1, 2, 3, 4]}, headers=x).status_code == 200
    assert client.patch(f"/api/bookings/{b['id']}/signature", json={"dataBase64": "c2lnbg=="}, headers=x).status_code == 200
    r = client.patch(f"/api/bookings/{b['id']}/advance", json={}, headers=x)
    assert r.status_code == 200 and r.get_json()["status"] == "Completed", r.get_json()
    return b


def test_referrer_paid_300_only_after_referred_visit_completes(client, monkeypatch):
    a = register_and_login(client, email="a@example.com", phone="9876500001")
    b = register_and_login(client, email="b@example.com", phone="9876500002")
    code = client.get("/api/me/referral", headers=auth_headers(a["token"])).get_json()["code"]
    assert code.startswith("RC")

    # Own code and bogus codes are refused.
    assert client.post("/api/me/referral/apply", json={"code": code}, headers=auth_headers(a["token"])).status_code == 400
    assert client.post("/api/me/referral/apply", json={"code": "NOPE"}, headers=auth_headers(b["token"])).status_code == 400

    r = client.post("/api/me/referral/apply", json={"code": code.lower()}, headers=auth_headers(b["token"]))
    assert r.status_code == 200, r.get_json()
    assert client.post("/api/me/referral/apply", json={"code": code}, headers=auth_headers(b["token"])).status_code == 400

    s = client.get("/api/me/referral", headers=auth_headers(a["token"])).get_json()
    assert (s["pending"], s["completed"]) == (1, 0)
    assert _coins("a@example.com") == 0  # nothing until the visit is done

    _complete_visit(client, monkeypatch, b)
    assert _coins("a@example.com") == 300
    s = client.get("/api/me/referral", headers=auth_headers(a["token"])).get_json()
    assert (s["pending"], s["completed"], s["coinsEarned"]) == (0, 1, 300)

    # A second completed visit by the same referred customer pays nothing more.
    _complete_visit(client, monkeypatch, b)
    assert _coins("a@example.com") == 300


def test_referral_coins_can_be_spent_on_pay_after_service_booking(client, monkeypatch):
    a = register_and_login(client, email="a2@example.com", phone="9876500011")
    b = register_and_login(client, email="b2@example.com", phone="9876500012")
    code = client.get("/api/me/referral", headers=auth_headers(a["token"])).get_json()["code"]
    assert client.post("/api/me/referral/apply", json={"code": code},
                       headers=auth_headers(b["token"])).status_code == 200
    _complete_visit(client, monkeypatch, b)
    assert _coins("a2@example.com") == 300
    sid = client.get("/api/services").get_json()[0]["id"]
    r = client.post("/api/bookings/cart",
                    json={"serviceIds": [sid], "useCoins": True, "paymentMode": "pay_after_service",
                          "area": "Home", "addressLine": "Gangapur Road, Nashik"},
                    headers={**auth_headers(a["token"]), "Idempotency-Key": "ref-spend-0001"})
    assert r.status_code == 201, r.get_json()
    assert r.get_json()["pricing"]["coinsRedeemed"] == 300
    assert _coins("a2@example.com") == 0
