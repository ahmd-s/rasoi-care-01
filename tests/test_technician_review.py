"""Owner review of a technician application: documents, payroll pay,
rejection, vehicle registration, redaction and migration safety."""
import pytest

import app as app_module
import database
from conftest import auth_headers

OWNER_EMAIL = "review-owner@example.com"
CLAIMS = {
    "tech-token": dict(uid="tech-uid", email=None, email_verified=False,
                       sign_in_provider="phone", phone_number="+918668690490"),
    "owner-token": dict(uid="owner-uid", email=OWNER_EMAIL, email_verified=True,
                        sign_in_provider="google.com", phone_number=None),
}
DOCS = {
    "aadharDocumentUrl": "https://firebasestorage.googleapis.com/v0/b/b/o/a.jpg?alt=media&token=t",
    "aadharDocumentBackUrl": "https://firebasestorage.googleapis.com/v0/b/b/o/b.jpg?alt=media&token=t",
    "panDocumentUrl": "https://firebasestorage.googleapis.com/v0/b/b/o/p.jpg?alt=media&token=t",
}


@pytest.fixture(autouse=True)
def _stub(monkeypatch):
    monkeypatch.setattr(app_module, "verify_firebase_token",
                        lambda t: ({"name": None, **CLAIMS[t]} if t in CLAIMS else None))
    monkeypatch.setattr(app_module, "_STAFF_BOOTSTRAP_OWNER_EMAILS", {OWNER_EMAIL})
    monkeypatch.setattr(app_module, "_TECH_DOCS_DEFERRED", False)


def _tech_headers():
    return auth_headers("tech-token")


def _owner_headers(client):
    r = client.post("/api/staff/bootstrap", json={}, headers=auth_headers("owner-token"))
    assert r.status_code == 200
    return auth_headers("owner-token")


def _staff_headers(client):
    login = client.post("/api/staff/login", json={"phone": "9822000002", "pin": "1234"})
    assert login.status_code == 200, login.get_json()
    return auth_headers(login.get_json()["token"])


def _applicant(client, *, employment="payroll", docs=True, submit=True):
    tech = client.post("/api/technician/bootstrap", json={"name": "Asha Kale"},
                       headers=_tech_headers()).get_json()
    body = {"employmentType": employment}
    if docs:
        body.update(DOCS)
    if submit:
        body["submit"] = True
    r = client.patch("/api/technician/me", json=body, headers=_tech_headers())
    assert r.status_code == 200, r.get_json()
    return tech["id"]


def _verify(client, tid, body=None, headers=None):
    return client.patch(f"/api/technicians/{tid}/verify", json=body,
                        headers=headers or _owner_headers(client))


# ------------------------------------------------------------------ migration
def test_new_columns_exist_and_default_to_null(client):
    tid = _applicant(client)
    conn = database.get_db()
    row = conn.execute("SELECT * FROM technicians WHERE id = ?", (tid,)).fetchone()
    conn.close()
    for col in ("vehicle_registration", "basic_salary_paise", "petrol_allowance_paise",
                "rejected_at", "rejection_reason"):
        assert col in row.keys()
        assert row[col] is None, f"{col} must not be defaulted"


def test_migration_is_repeatable_and_never_resets_owner_set_pay(client):
    tid = _applicant(client)
    assert _verify(client, tid, {"basicSalaryPaise": 2500000, "petrolAllowancePaise": 150000}).status_code == 200
    database.init_db()
    database.init_db()
    conn = database.get_db()
    row = conn.execute("SELECT * FROM technicians WHERE id = ?", (tid,)).fetchone()
    conn.close()
    assert row["basic_salary_paise"] == 2500000
    assert row["petrol_allowance_paise"] == 150000


def test_upgrading_a_database_that_predates_these_columns_keeps_its_rows(client):
    tid = _applicant(client)
    conn = database.get_db()
    for col in ("vehicle_registration", "basic_salary_paise", "petrol_allowance_paise",
                "rejected_at", "rejection_reason"):
        conn.execute(f"ALTER TABLE technicians DROP COLUMN {col}")
    conn.commit()
    conn.close()
    database.init_db()
    conn = database.get_db()
    row = conn.execute("SELECT * FROM technicians WHERE id = ?", (tid,)).fetchone()
    conn.close()
    assert row["name"] == "Asha Kale" and row["employment_type"] == "payroll"
    assert row["basic_salary_paise"] is None and row["vehicle_registration"] is None


# ------------------------------------------------------------ vehicle number
@pytest.mark.parametrize("typed,stored", [
    ("mh31ab1234", "MH31AB1234"),
    ("MH 31 AB 1234", "MH31AB1234"),
    ("mh-12-de-1433", "MH12DE1433"),
    ("DL1SAB1234", "DL1SAB1234"),
    ("22 BH 1234 AA", "22BH1234AA"),
])
def test_vehicle_registration_is_normalised_and_saved(client, typed, stored):
    _applicant(client)
    r = client.patch("/api/technician/me", json={"vehicleRegistration": typed}, headers=_tech_headers())
    assert r.status_code == 200
    assert r.get_json()["vehicleRegistration"] == stored
    assert client.get("/api/technician/me", headers=_tech_headers()).get_json()["vehicleRegistration"] == stored


@pytest.mark.parametrize("bad", ["1234", "MH31", "ABCDEFGH", "MH31AB12345", "<script>", "MH31AB123$"])
def test_invalid_vehicle_registration_is_rejected_not_repaired(client, bad):
    _applicant(client)
    r = client.patch("/api/technician/me", json={"vehicleRegistration": bad}, headers=_tech_headers())
    assert r.status_code == 400
    assert "vehicleRegistration" in r.get_json()["fields"]
    assert client.get("/api/technician/me", headers=_tech_headers()).get_json()["vehicleRegistration"] is None


def test_blank_vehicle_registration_leaves_the_saved_one_alone(client):
    _applicant(client)
    client.patch("/api/technician/me", json={"vehicleRegistration": "MH31AB1234"}, headers=_tech_headers())
    r = client.patch("/api/technician/me", json={"vehicleRegistration": "  "}, headers=_tech_headers())
    assert r.status_code == 200 and r.get_json()["vehicleRegistration"] == "MH31AB1234"


def test_owner_and_staff_can_see_the_vehicle_registration(client):
    tid = _applicant(client)
    client.patch("/api/technician/me", json={"vehicleRegistration": "MH31AB1234"}, headers=_tech_headers())
    for headers in (_owner_headers(client), _staff_headers(client)):
        rows = client.get("/api/technicians", headers=headers).get_json()
        assert next(t for t in rows if t["id"] == tid)["vehicleRegistration"] == "MH31AB1234"


# ------------------------------------------------------------- payroll accept
def test_payroll_acceptance_requires_both_amounts_and_defaults_nothing(client):
    tid = _applicant(client)
    for body in (None, {}, {"basicSalaryPaise": 2500000}, {"petrolAllowancePaise": 150000}):
        r = _verify(client, tid, body)
        assert r.status_code == 400, body
        assert r.get_json()["fields"]
    conn = database.get_db()
    row = conn.execute("SELECT verified, basic_salary_paise FROM technicians WHERE id = ?", (tid,)).fetchone()
    conn.close()
    assert row["verified"] == 0 and row["basic_salary_paise"] is None


@pytest.mark.parametrize("body", [
    {"basicSalaryPaise": 0, "petrolAllowancePaise": 100},
    {"basicSalaryPaise": -5, "petrolAllowancePaise": 100},
    {"basicSalaryPaise": 2500000, "petrolAllowancePaise": -1},
    {"basicSalaryPaise": "25000", "petrolAllowancePaise": 100},
    {"basicSalaryPaise": True, "petrolAllowancePaise": 100},
    {"basicSalaryPaise": 25000.5, "petrolAllowancePaise": 100},
    {"basicSalaryPaise": 10 ** 12, "petrolAllowancePaise": 100},
])
def test_payroll_amounts_are_validated_not_coerced(client, body):
    tid = _applicant(client)
    assert _verify(client, tid, body).status_code == 400


def test_owner_accepts_payroll_and_the_amounts_are_persisted_and_shown(client):
    tid = _applicant(client)
    r = _verify(client, tid, {"basicSalaryPaise": 2500000, "petrolAllowancePaise": 150000})
    assert r.status_code == 200
    body = r.get_json()
    assert body["verified"] is True and body["partnerCode"].startswith("RC-")
    assert body["basicSalaryPaise"] == 2500000 and body["petrolAllowancePaise"] == 150000
    mine = client.get("/api/technician/me", headers=_tech_headers()).get_json()
    assert mine["basicSalaryPaise"] == 2500000 and mine["petrolAllowancePaise"] == 150000
    earnings = client.get("/api/technician/earnings", headers=_tech_headers()).get_json()
    assert earnings["basicSalaryPaise"] == 2500000 and earnings["petrolAllowancePaise"] == 150000
    # commission rules for payroll are untouched
    assert earnings["commissionRate"] == app_module.PAYROLL_COMMISSION_RATE


def test_an_explicit_zero_petrol_allowance_is_allowed_but_zero_salary_is_not(client):
    tid = _applicant(client)
    assert _verify(client, tid, {"basicSalaryPaise": 1800000, "petrolAllowancePaise": 0}).status_code == 200
    conn = database.get_db()
    row = conn.execute("SELECT petrol_allowance_paise FROM technicians WHERE id = ?", (tid,)).fetchone()
    conn.close()
    assert row["petrol_allowance_paise"] == 0


def test_only_the_owner_can_accept_a_payroll_technician(client):
    tid = _applicant(client)
    r = _verify(client, tid, {"basicSalaryPaise": 2500000, "petrolAllowancePaise": 150000},
                headers=_staff_headers(client))
    assert r.status_code == 403
    conn = database.get_db()
    assert conn.execute("SELECT verified FROM technicians WHERE id = ?", (tid,)).fetchone()["verified"] == 0
    conn.close()


def test_staff_never_receive_salary_or_allowance(client):
    tid = _applicant(client)
    assert _verify(client, tid, {"basicSalaryPaise": 2500000, "petrolAllowancePaise": 150000}).status_code == 200
    staff_view = next(t for t in client.get("/api/technicians", headers=_staff_headers(client)).get_json()
                      if t["id"] == tid)
    assert staff_view["basicSalaryPaise"] is None and staff_view["petrolAllowancePaise"] is None
    owner_view = next(t for t in client.get("/api/technicians", headers=_owner_headers(client)).get_json()
                      if t["id"] == tid)
    assert owner_view["basicSalaryPaise"] == 2500000


def test_reverifying_a_configured_payroll_technician_needs_no_body_and_keeps_pay(client):
    tid = _applicant(client)
    _verify(client, tid, {"basicSalaryPaise": 2500000, "petrolAllowancePaise": 150000})
    r = _verify(client, tid)
    assert r.status_code == 200 and r.get_json()["basicSalaryPaise"] == 2500000


def test_outsourced_technician_is_accepted_as_before_and_gets_no_pay_fields(client):
    tid = _applicant(client, employment="outsourced")
    r = _verify(client, tid)
    assert r.status_code == 200
    assert r.get_json()["basicSalaryPaise"] is None
    earnings = client.get("/api/technician/earnings", headers=_tech_headers()).get_json()
    assert earnings["commissionRate"] == app_module.OUTSOURCED_COMMISSION_RATE
    assert earnings["basicSalaryPaise"] is None


def test_compensation_is_refused_for_an_outsourced_technician(client):
    tid = _applicant(client, employment="outsourced")
    r = _verify(client, tid, {"basicSalaryPaise": 2500000, "petrolAllowancePaise": 100})
    assert r.status_code == 400
    conn = database.get_db()
    row = conn.execute("SELECT verified, basic_salary_paise FROM technicians WHERE id = ?", (tid,)).fetchone()
    conn.close()
    assert row["verified"] == 0 and row["basic_salary_paise"] is None


# ------------------------------------------------------------------ documents
def test_acceptance_is_blocked_and_explains_which_documents_are_missing(client):
    tid = _applicant(client, employment="outsourced", docs=False, submit=False)
    client.patch("/api/technician/me", json={"aadharDocumentUrl": DOCS["aadharDocumentUrl"]},
                 headers=_tech_headers())
    r = _verify(client, tid)
    assert r.status_code == 409
    body = r.get_json()
    assert body["missingDocuments"] == ["Aadhaar back image", "PAN image"]
    assert "Aadhaar back image" in body["message"]
    conn = database.get_db()
    assert conn.execute("SELECT verified FROM technicians WHERE id = ?", (tid,)).fetchone()["verified"] == 0
    conn.close()


def test_missing_documents_are_listed_on_the_technician_record(client):
    tid = _applicant(client, employment="outsourced", docs=False, submit=False)
    rows = client.get("/api/technicians", headers=_owner_headers(client)).get_json()
    rec = next(t for t in rows if t["id"] == tid)
    assert rec["missingDocuments"] == ["Aadhaar front image", "Aadhaar back image", "PAN image"]
    assert rec["aadharDocumentUrl"] is None  # URLs stay redacted for staff/owner listings


def test_documents_deferred_mode_allows_acceptance_without_documents(client, monkeypatch):
    monkeypatch.setattr(app_module, "_TECH_DOCS_DEFERRED", True)
    tid = _applicant(client, employment="outsourced", docs=False)
    assert _verify(client, tid).status_code == 200


def test_legacy_admin_created_technicians_are_not_asked_for_documents(client):
    conn = database.get_db()
    conn.execute("INSERT INTO technicians (id, name, category, area, verified, online, rating, rating_count, "
                 "jobs_completed) VALUES ('legacy1','Legacy Tech','RasoiAir','Pune',0,0,5.0,0,0)")
    conn.commit()
    conn.close()
    assert _verify(client, "legacy1").status_code == 200


# ------------------------------------------------------------------ rejection
def test_rejection_needs_a_reason_and_is_visible_to_the_technician(client):
    tid = _applicant(client)
    assert client.patch(f"/api/technicians/{tid}/reject", json={},
                        headers=_owner_headers(client)).status_code == 400
    assert client.patch(f"/api/technicians/{tid}/reject", json={"reason": "no"},
                        headers=_owner_headers(client)).status_code == 400
    r = client.patch(f"/api/technicians/{tid}/reject", json={"reason": "PAN photo is unreadable"},
                     headers=_owner_headers(client))
    assert r.status_code == 200
    assert r.get_json()["reviewStatus"] == "rejected"
    mine = client.get("/api/technician/me", headers=_tech_headers()).get_json()
    assert mine["verified"] is False and mine["online"] is False
    assert mine["rejectionReason"] == "PAN photo is unreadable" and mine["rejectedAt"]


def test_resubmitting_after_a_rejection_returns_to_the_review_queue(client):
    tid = _applicant(client)
    client.patch(f"/api/technicians/{tid}/reject", json={"reason": "PAN photo is unreadable"},
                 headers=_owner_headers(client))
    r = client.patch("/api/technician/me", json={"submit": True}, headers=_tech_headers())
    assert r.get_json()["reviewStatus"] == "pending"
    assert r.get_json()["rejectionReason"] is None


def test_a_verified_technician_cannot_be_rejected(client):
    tid = _applicant(client, employment="outsourced")
    assert _verify(client, tid).status_code == 200
    r = client.patch(f"/api/technicians/{tid}/reject", json={"reason": "changed my mind"},
                     headers=_owner_headers(client))
    assert r.status_code == 409


def test_rejecting_requires_a_signed_in_owner_or_staff(client):
    tid = _applicant(client)
    assert client.patch(f"/api/technicians/{tid}/reject", json={"reason": "bad photo"}).status_code in (401, 403)
    assert client.patch(f"/api/technicians/{tid}/reject", json={"reason": "bad photo"},
                        headers=_tech_headers()).status_code in (401, 403)


def test_accepting_clears_an_earlier_rejection(client):
    tid = _applicant(client, employment="outsourced")
    client.patch(f"/api/technicians/{tid}/reject", json={"reason": "photo unreadable"},
                 headers=_owner_headers(client))
    r = _verify(client, tid)
    assert r.get_json()["reviewStatus"] == "verified" and r.get_json()["rejectionReason"] is None


# ------------------------------------------------- pay for an accepted technician
def _accepted_without_pay(client, employment="payroll"):
    """A technician accepted before pay existed: verified, payroll, pay unset."""
    tid = _applicant(client, employment=employment, docs=False, submit=False)
    conn = database.get_db()
    conn.execute("UPDATE technicians SET verified = 1, online = 1 WHERE id = ?", (tid,))
    conn.commit()
    conn.close()
    return tid


def _set_pay(client, tid, body, headers=None):
    return client.patch(f"/api/technicians/{tid}/compensation", json=body,
                        headers=headers or _owner_headers(client))


def test_owner_can_set_pay_for_an_already_accepted_payroll_technician(client):
    tid = _accepted_without_pay(client)
    r = _set_pay(client, tid, {"basicSalaryPaise": 2200000, "petrolAllowancePaise": 120000})
    assert r.status_code == 200
    assert r.get_json()["basicSalaryPaise"] == 2200000 and r.get_json()["petrolAllowancePaise"] == 120000
    # needs no documents: this technician was accepted before they were required
    conn = database.get_db()
    row = conn.execute("SELECT basic_salary_paise, petrol_allowance_paise FROM technicians WHERE id = ?",
                       (tid,)).fetchone()
    conn.close()
    assert (row["basic_salary_paise"], row["petrol_allowance_paise"]) == (2200000, 120000)
    # and it survives restarts, then can be corrected later
    database.init_db()
    assert _set_pay(client, tid, {"basicSalaryPaise": 2300000, "petrolAllowancePaise": 0}).status_code == 200
    mine = client.get("/api/technician/me", headers=_tech_headers()).get_json()
    assert mine["basicSalaryPaise"] == 2300000 and mine["petrolAllowancePaise"] == 0


@pytest.mark.parametrize("body", [
    {}, {"basicSalaryPaise": 2200000}, {"petrolAllowancePaise": 100},
    {"basicSalaryPaise": 0, "petrolAllowancePaise": 100},
    {"basicSalaryPaise": -1, "petrolAllowancePaise": 100},
    {"basicSalaryPaise": "22000", "petrolAllowancePaise": 100},
    {"basicSalaryPaise": True, "petrolAllowancePaise": 100},
    {"basicSalaryPaise": 2200000, "petrolAllowancePaise": -5},
    {"basicSalaryPaise": 10 ** 12, "petrolAllowancePaise": 0},
])
def test_pay_edit_is_validated_and_defaults_nothing(client, body):
    tid = _accepted_without_pay(client)
    assert _set_pay(client, tid, body).status_code == 400
    conn = database.get_db()
    assert conn.execute("SELECT basic_salary_paise FROM technicians WHERE id = ?",
                        (tid,)).fetchone()["basic_salary_paise"] is None
    conn.close()


def test_only_the_owner_can_edit_pay(client):
    tid = _accepted_without_pay(client)
    body = {"basicSalaryPaise": 2200000, "petrolAllowancePaise": 100}
    assert _set_pay(client, tid, body, headers=_staff_headers(client)).status_code == 403
    assert client.patch(f"/api/technicians/{tid}/compensation", json=body).status_code in (401, 403)
    assert client.patch(f"/api/technicians/{tid}/compensation", json=body,
                        headers=_tech_headers()).status_code in (401, 403)


def test_pay_edit_is_refused_for_outsourced_and_for_unaccepted_technicians(client):
    out = _accepted_without_pay(client, employment="outsourced")
    body = {"basicSalaryPaise": 2200000, "petrolAllowancePaise": 100}
    assert _set_pay(client, out, body).status_code == 409
    pending = "pending-payroll"
    conn = database.get_db()
    conn.execute("INSERT INTO technicians (id, name, category, area, verified, online, rating, rating_count, "
                 "jobs_completed, employment_type) VALUES (?, 'P', 'RasoiAir', 'Pune', 0, 0, 5.0, 0, 0, 'payroll')",
                 (pending,))
    conn.commit()
    conn.close()
    assert _set_pay(client, pending, body).status_code == 409
    assert _set_pay(client, "nope", body).status_code == 404


def test_reverifying_an_accepted_applicant_never_demands_documents(client):
    tid = _accepted_without_pay(client, employment="outsourced")
    assert _verify(client, tid).status_code == 200  # no documents on file, already accepted
