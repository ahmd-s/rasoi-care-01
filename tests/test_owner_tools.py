"""Owner tools: service prices, payouts + payment slip, escalations, live journeys."""
import pytest

import app as app_module
import database
from conftest import register_and_login, auth_headers, mock_firebase_claims

OWNER_EMAIL = "owner@rasoicare.test"
CLAIMS = {
    "owner-token": dict(uid="owner-uid", email=OWNER_EMAIL, email_verified=True, sign_in_provider="google.com"),
    "tech-token": dict(uid="tech-uid", email="t@example.com", email_verified=True, sign_in_provider="google.com"),
}
OWNER = auth_headers("owner-token")
TECH = auth_headers("tech-token")


@pytest.fixture(autouse=True)
def _stub(monkeypatch):
    monkeypatch.setattr(app_module, "verify_firebase_token",
                        lambda tok: {"name": None, "phone_number": None, **CLAIMS[tok]} if tok in CLAIMS else None)
    monkeypatch.setattr(app_module, "_STAFF_BOOTSTRAP_OWNER_EMAILS", {OWNER_EMAIL})


def _owner(client):
    assert client.post("/api/staff/bootstrap", json={}, headers=OWNER).status_code == 200


def _tech(client):
    t = client.post("/api/technician/bootstrap", json={"name": "Tech", "area": "Nashik"}, headers=TECH).get_json()
    conn = database.get_db()
    conn.execute("UPDATE technicians SET verified = 1, online = 1 WHERE id = ?", (t["id"],))
    conn.commit(); conn.close()
    return t


def _book(client, user, variant, key):
    return client.post("/api/bookings/cart", json={
        "serviceIds": ["svc_chimney_filter_clean"], "useCoins": False, "variantId": variant,
        "paymentMode": "pay_after_service", "area": "Home", "addressLine": "Gangapur Road, Nashik"},
        headers={**auth_headers(user["token"]), "Idempotency-Key": key})


def test_owner_changes_prices_and_checkout_follows(client):
    _owner(client); _tech(client)
    cat = client.get("/api/owner/catalog", headers=OWNER).get_json()
    filt = next(c for c in cat if c["id"] == "svc_chimney_filter_clean")
    assert filt["price"] == 499 and filt["variantPrices"]["chimney-touch-panel"] == 449
    r = client.patch("/api/owner/services/svc_chimney_filter_clean",
                     json={"price": 549, "variantPrices": {"chimney-touch-panel": 479, "chimney-push-button": None}},
                     headers=OWNER)
    assert r.status_code == 200
    pub = {s["id"]: s for s in client.get("/api/services").get_json()}["svc_chimney_filter_clean"]
    assert pub["price"] == 549 and pub["variantPrices"] == {"chimney-touch-panel": 479, "chimney-slanted": 499}
    user = register_and_login(client)
    assert _book(client, user, "chimney-touch-panel", "own-0000001").get_json()["pricing"]["subtotal"] == 479
    assert _book(client, user, "chimney-push-button", "own-0000002").get_json()["pricing"]["subtotal"] == 549
    bad = client.patch("/api/owner/services/svc_chimney_filter_clean",
                       json={"variantPrices": {"made-up": 1}}, headers=OWNER)
    assert bad.status_code == 400


def test_only_owner_can_change_prices_or_record_payouts(client):
    _tech(client)
    assert client.patch("/api/owner/services/svc_chimney_filter_clean", json={"price": 1}).status_code == 401
    assert client.post("/api/owner/payouts/x", json={"month": "2026-12", "amountPaise": 1}).status_code == 401


def test_recorded_payout_becomes_technicians_payment_slip(client):
    _owner(client)
    tech = _tech(client)
    rows = client.get("/api/owner/payouts?month=2026-12", headers=OWNER).get_json()
    assert rows[0]["technicianId"] == tech["id"] and rows[0]["payoutSlip"] is None
    r = client.post(f"/api/owner/payouts/{tech['id']}",
                    json={"month": "2026-12", "amountPaise": 1_250_000, "reference": "UTR123"}, headers=OWNER)
    assert r.status_code == 201
    slip = client.get("/api/technician/report?month=2026-12", headers=TECH).get_json()["payoutSlip"]
    assert slip["amountPaise"] == 1_250_000 and slip["reference"] == "UTR123"


def test_escalations_list_and_resolve_and_live_journeys(client):
    _owner(client)
    tech = _tech(client)
    user = register_and_login(client)
    b = _book(client, user, "chimney-slanted", "own-0000003").get_json()["bookings"][0]
    conn = database.get_db()
    conn.execute("UPDATE bookings SET technician_id = ?, status = 'On the way' WHERE id = ?", (tech["id"], b["id"]))
    conn.execute("INSERT INTO technician_live_locations (technician_id, lat, lng, updated_at) VALUES (?,?,?,?)",
                 (tech["id"], 19.99, 73.78, "2026-12-08T10:00:00Z"))
    conn.commit(); conn.close()
    assert client.post(f"/api/technician/bookings/{b['id']}/escalate", json={"reason": "Gate locked"},
                       headers=TECH).status_code == 201
    esc = client.get("/api/escalations", headers=OWNER).get_json()
    assert esc[0]["reason"] == "Gate locked" and esc[0]["bookingId"] == b["id"]
    assert client.patch(f"/api/escalations/{esc[0]['id']}/resolve", headers=OWNER).status_code == 200
    assert client.get("/api/escalations", headers=OWNER).get_json() == []
    live = client.get("/api/owner/live-journeys", headers=OWNER).get_json()
    assert live[0]["bookingId"] == b["id"] and live[0]["status"] == "On the way" and live[0]["lat"] == 19.99


def test_catalog_lists_types_per_appliance(client):
    _owner(client)
    cat = {c["id"]: c for c in client.get("/api/owner/catalog", headers=OWNER).get_json()}
    assert [t["label"] for t in cat["svc_chimney_filter_clean"]["types"]] == \
        ["Touch panel", "Push button", "Inclined decorative"]
    assert cat["svc_all_appliance_checkup"]["types"] == []
