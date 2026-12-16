from app.core.security import hash_password, verify_password


def test_health_reports_mock_mode(client):
    response = client.get("/api/health")
    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "ok"
    assert body["provider_mode"] == "mock"
    assert body["provider_ready"] is True
    assert "pey_api_key" not in response.text.lower()


def test_register_login_me_and_seeded_catalog(client, auth):
    reg = auth()
    assert reg["data"]["user"]["email"] == "duena@tikepay.mx"
    assert reg["data"]["business"]["name"] == "Taquería Doña Rosa"
    headers = reg["headers"]

    me = client.get("/api/auth/me", headers=headers)
    assert me.status_code == 200
    assert me.json()["user"]["role"] == "owner"

    products = client.get("/api/products", headers=headers)
    assert products.status_code == 200
    items = products.json()
    assert len(items) == 9
    by_name = {p["name"]: p["price_cents"] for p in items}
    assert by_name["Café"] == 2500
    assert by_name["Hamburguesa"] == 6500

    login = client.post(
        "/api/auth/login",
        json={"email": "DUENA@tikepay.mx", "password": "secreto123"},
    )
    assert login.status_code == 200
    assert login.json()["access_token"]


def test_duplicate_email_and_wrong_password(client, auth):
    auth()
    duplicate = client.post(
        "/api/auth/register",
        json={
            "business_name": "Otro",
            "business_type": "Cafetería",
            "name": "Otro",
            "email": "duena@tikepay.mx",
            "password": "secreto123",
        },
    )
    assert duplicate.status_code == 409
    wrong = client.post(
        "/api/auth/login",
        json={"email": "duena@tikepay.mx", "password": "incorrecta"},
    )
    assert wrong.status_code == 401


def test_password_hashing_and_token_required(client):
    hashed = hash_password("secreto123")
    assert hashed != "secreto123"
    assert verify_password("secreto123", hashed)
    assert not verify_password("otra", hashed)
    assert client.get("/api/products").status_code == 401
    assert client.get("/api/auth/me", headers={"Authorization": "Bearer invalid"}).status_code == 401


def test_tenant_isolation(client, auth):
    first = auth(email="uno@tikepay.mx", business_name="Negocio Uno")
    second = auth(email="dos@tikepay.mx", business_name="Negocio Dos")
    product = first_product(client, first["headers"])
    sale = client.post(
        "/api/sales",
        headers=first["headers"],
        json={"items": [{"product_id": product["id"], "quantity": 1}]},
    ).json()
    payment = client.post(
        "/api/payments", headers=first["headers"], json={"sale_id": sale["id"]}
    ).json()

    assert client.get(f"/api/products", headers=second["headers"]).json()[0]["business_id"] != first["data"]["business"]["id"]
    assert client.put(
        f"/api/products/{product['id']}",
        headers=second["headers"],
        json={"price_cents": 1},
    ).status_code == 404
    assert client.get(f"/api/sales/{sale['id']}", headers=second["headers"]).status_code == 404
    assert client.get(f"/api/payments/{payment['id']}", headers=second["headers"]).status_code == 404
    assert client.post(
        "/api/payments", headers=second["headers"], json={"sale_id": sale["id"]}
    ).status_code == 404


def first_product(client, headers):
    return client.get("/api/products", headers=headers).json()[0]
