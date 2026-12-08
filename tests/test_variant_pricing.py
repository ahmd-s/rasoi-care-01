"""Preview catalogue: prices that depend on the appliance type picked."""
import database
from conftest import register_and_login, auth_headers
from test_booking_flow import _tech, _stub_firebase  # noqa: F401


def _book(client, user, sid, variant=None, key="vp-00000001"):
    body = {"serviceIds": [sid], "useCoins": False, "paymentMode": "pay_after_service",
            "area": "Home", "addressLine": "Gangapur Road, Nashik"}
    if variant:
        body["variantId"] = variant
    return client.post("/api/bookings/cart", json=body,
                       headers={**auth_headers(user["token"]), "Idempotency-Key": key})


def test_chimney_filter_cleaning_is_priced_by_type(client):
    _tech(client, "tech-token", category="RasoiAir")
    user = register_and_login(client)
    expected = {"chimney-touch-panel": 449, "chimney-push-button": 399, "chimney-slanted": 499, None: 499}
    for i, (variant, price) in enumerate(expected.items()):
        r = _book(client, user, "svc_chimney_filter_clean", variant, key=f"vp-filter-{i:04d}")
        assert r.status_code == 201, r.get_json()
        assert r.get_json()["pricing"]["subtotal"] == price, variant
        if variant:
            assert database.APPLIANCE_VARIANT_LABELS[variant] in r.get_json()["bookings"][0]["service"]


def test_types_without_override_use_base_price(client):
    _tech(client, "tech-token", category="RasoiAir")
    user = register_and_login(client)
    r = _book(client, user, "svc_chimney_deep_clean_full", "chimney-push-button")
    assert r.get_json()["pricing"]["subtotal"] == 1299
    r = _book(client, user, "svc_cooktop_deep_clean_full", "cooktop-glass-3-burner", key="vp-00000002")
    assert r.get_json()["pricing"]["subtotal"] == 449
    r = _book(client, user, "svc_cooktop_deep_clean_full", "cooktop-steel-3-burner", key="vp-00000003")
    assert r.get_json()["pricing"]["subtotal"] == 349


def test_unknown_type_is_refused(client):
    _tech(client, "tech-token", category="RasoiAir")
    user = register_and_login(client)
    r = _book(client, user, "svc_chimney_filter_clean", "chimney-made-up")
    assert r.status_code == 400


def test_quote_based_and_checkup_services_can_be_booked(client):
    _tech(client, "tech-token", category="RasoiAir")
    user = register_and_login(client)
    r = _book(client, user, "svc_fridge_service_request", "refrigerator-double-door")
    assert r.status_code == 201, r.get_json()
    assert r.get_json()["pricing"]["subtotal"] == 0
    r = _book(client, user, "svc_all_appliance_checkup", key="vp-00000009")
    assert r.status_code == 201, r.get_json()
    assert r.get_json()["pricing"]["subtotal"] == 299
