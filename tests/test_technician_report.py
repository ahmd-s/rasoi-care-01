"""Technician Money & Performance report (carepoint-preview)."""
import database
from conftest import register_and_login, auth_headers, mock_firebase_claims

X = auth_headers("x")


def _tech(client, monkeypatch, payroll=False):
    mock_firebase_claims(monkeypatch, uid="tech-rep", email="tech-rep@example.com",
                         email_verified=True, name="Rep Tech")
    tech = client.post("/api/technician/bootstrap",
                       json={"name": "Rep Tech", "category": "RasoiAir", "area": "Test Area"},
                       headers=X).get_json()
    conn = database.get_db()
    conn.execute("UPDATE technicians SET verified = 1, online = 1, employment_type = ?, "
                 "basic_salary_paise = ?, bank_account_number = ? WHERE id = ?",
                 ("payroll" if payroll else "outsourced", 2_000_000 if payroll else None,
                  "123456784321", tech["id"]))
    conn.commit(); conn.close()
    return tech


def _complete(client, user, variant="chimney-touch-panel", key="rep-00000001"):
    r = client.post("/api/bookings/cart", json={
        "serviceIds": ["svc_chimney_filter_clean"], "useCoins": False, "variantId": variant,
        "paymentMode": "pay_after_service", "area": "Home", "addressLine": "Gangapur Road, Nashik"},
        headers={**auth_headers(user["token"]), "Idempotency-Key": key})
    b = r.get_json()["bookings"][0]
    client.patch(f"/api/bookings/{b['id']}/assign", json={}, headers=X)
    conn = database.get_db()
    tid = conn.execute("SELECT id FROM technicians LIMIT 1").fetchone()["id"]
    conn.execute("UPDATE bookings SET technician_id = ?, status = 'In Progress' WHERE id = ?", (tid, b["id"]))
    conn.commit(); conn.close()
    for kind in ("before", "after"):
        client.patch(f"/api/bookings/{b['id']}/photo", json={"kind": kind, "dataBase64": "cGhvdG8="}, headers=X)
    client.patch(f"/api/bookings/{b['id']}/signature", json={"dataBase64": "c2lnbg=="}, headers=X)
    client.patch(f"/api/technician/bookings/{b['id']}/checklist", json={"done": [0, 1, 2, 3, 4]}, headers=X)
    r = client.patch(f"/api/bookings/{b['id']}/advance", json={}, headers=X)
    assert r.get_json()["status"] == "Completed", r.get_json()
    return b


def test_commission_is_on_service_price_before_fee_and_gst(client, monkeypatch):
    _tech(client, monkeypatch, payroll=True)
    user = register_and_login(client)
    _complete(client, user)  # touch-panel filter cleaning: service price Rs 449
    rep = client.get("/api/technician/report", headers=X).get_json()
    job = rep["jobs"][0]
    assert job["serviceBasePaise"] == 44900
    assert job["commissionPaise"] == 4490  # 10% for payroll
    assert rep["commissionTotalPaise"] == 4490
    assert rep["basicSalaryPaise"] == 2_000_000
    assert rep["estimatedPayoutPaise"] == 2_000_000 + 4490
    assert rep["payoutAccountLast4"] == "4321"
    assert rep["completedJobs"] == 1 and rep["averageRating"] is None


def test_ratings_and_appliance_breakdown(client, monkeypatch):
    _tech(client, monkeypatch)
    user = register_and_login(client)
    b = _complete(client, user)
    conn = database.get_db()
    conn.execute("UPDATE bookings SET tech_rating = 4 WHERE id = ?", (b["id"],))
    conn.commit(); conn.close()
    rep = client.get("/api/technician/report", headers=X).get_json()
    assert rep["jobs"][0]["commissionPaise"] == 26940  # 60% for outsourced
    assert rep["ratingCounts"]["4"] == 1 and rep["averageRating"] == 4
    assert rep["appliances"] == [{"appliance": "Chimney", "jobs": 1, "ratedJobs": 1, "averageStars": 4.0}]


def test_other_month_is_empty_and_report_needs_sign_in(client, monkeypatch):
    _tech(client, monkeypatch)
    rep = client.get("/api/technician/report?month=2020-01", headers=X).get_json()
    assert rep["month"] == "2020-01" and rep["jobs"] == []
    assert client.get("/api/technician/report").status_code == 401
