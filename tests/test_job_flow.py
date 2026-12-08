"""Technician job flow (carepoint-preview): work notes, checklist, chat, escalate."""
import database
from conftest import register_and_login, auth_headers, mock_firebase_claims

X = auth_headers("x")


def _in_progress(client, monkeypatch, service_index=0):
    mock_firebase_claims(monkeypatch, uid="tech-jf", email="tech-jf@example.com",
                         email_verified=True, name="JF Tech")
    tech = client.post("/api/technician/bootstrap",
                       json={"name": "JF Tech", "category": "RasoiSpark", "area": "Test Area"},
                       headers=X).get_json()
    conn = database.get_db()
    conn.execute("UPDATE technicians SET verified = 1, online = 1 WHERE id = ?", (tech["id"],))
    conn.commit(); conn.close()
    user = register_and_login(client)
    sid = client.get("/api/services").get_json()[service_index]["id"]
    b = client.post("/api/bookings", json={"service_id": sid}, headers=auth_headers(user["token"])).get_json()
    assert client.patch(f"/api/bookings/{b['id']}/claim", json={}, headers=X).status_code == 200
    assert client.patch(f"/api/bookings/{b['id']}/advance", json={}, headers=X).status_code == 200
    d = client.get(f"/api/bookings/{b['id']}", headers=auth_headers(user["token"])).get_json()
    r = client.patch(f"/api/bookings/{b['id']}/advance",
                     json={"startCode": d["startCode"], "workNotes": "Filters very greasy"}, headers=X)
    assert r.status_code == 200 and r.get_json()["status"] == "In Progress", r.get_json()
    return user, b


def _ready_except_checklist(client, bid):
    for kind in ("before", "after"):
        client.patch(f"/api/bookings/{bid}/photo", json={"kind": kind, "dataBase64": "cGhvdG8="}, headers=X)
    client.patch(f"/api/bookings/{bid}/signature", json={"dataBase64": "c2lnbg=="}, headers=X)


def test_work_notes_and_checklist_gate_completion(client, monkeypatch):
    user, b = _in_progress(client, monkeypatch)
    jobs = client.get("/api/technician/bookings", headers=X).get_json()
    job = next(j for j in jobs if j["id"] == b["id"])
    assert job["workNotes"] == "Filters very greasy"
    assert len(job["checklist"]) == 5 and job["checklistDone"] == []
    _ready_except_checklist(client, b["id"])
    r = client.patch(f"/api/bookings/{b['id']}/advance", json={}, headers=X)
    assert r.status_code == 400 and "checklist" in r.get_json()["message"].lower()
    r = client.patch(f"/api/technician/bookings/{b['id']}/checklist", json={"done": [0, 1, 2, 9]}, headers=X)
    assert r.get_json()["checklistDone"] == [0, 1, 2]  # out-of-range index ignored
    assert client.patch(f"/api/bookings/{b['id']}/advance", json={}, headers=X).status_code == 400
    client.patch(f"/api/technician/bookings/{b['id']}/checklist", json={"done": [0, 1, 2, 3, 4]}, headers=X)
    r = client.patch(f"/api/bookings/{b['id']}/advance", json={}, headers=X)
    assert r.status_code == 200 and r.get_json()["status"] == "Completed"


def test_chat_between_customer_and_technician(client, monkeypatch):
    user, b = _in_progress(client, monkeypatch)
    cu = auth_headers(user["token"])
    assert client.post(f"/api/bookings/{b['id']}/messages", json={"body": "Gate code 12"}, headers=cu).status_code == 201
    r = client.post(f"/api/technician/bookings/{b['id']}/messages", json={"body": "Arriving in 5 min"}, headers=X)
    assert r.status_code == 201
    msgs = client.get(f"/api/bookings/{b['id']}/messages", headers=cu).get_json()
    assert [(m["sender"], m["body"]) for m in msgs] == [("customer", "Gate code 12"), ("technician", "Arriving in 5 min")]
    assert client.post(f"/api/bookings/{b['id']}/messages", json={"body": ""}, headers=cu).status_code == 400
    other = register_and_login(client, email="other@example.com", phone="9876511111")
    assert client.get(f"/api/bookings/{b['id']}/messages", headers=auth_headers(other["token"])).status_code == 404


def test_escalation_reaches_owner(client, monkeypatch):
    user, b = _in_progress(client, monkeypatch)
    r = client.post(f"/api/technician/bookings/{b['id']}/escalate",
                    json={"reason": "Customer not at home"}, headers=X)
    assert r.status_code == 201
    assert client.post(f"/api/technician/bookings/{b['id']}/escalate", json={"reason": ""}, headers=X).status_code == 400
    assert client.get("/api/escalations").status_code == 401
