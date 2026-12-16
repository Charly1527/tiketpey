def test_product_crud_and_soft_delete(client, auth):
    headers = auth()["headers"]
    created = client.post(
        "/api/products",
        headers=headers,
        json={"name": "Pastel", "category": "Postres", "price_cents": 3500},
    )
    assert created.status_code == 201
    product = created.json()
    assert product["price_cents"] == 3500

    duplicate = client.post(
        "/api/products",
        headers=headers,
        json={"name": "pastel", "category": "Postres", "price_cents": 1000},
    )
    assert duplicate.status_code == 409

    updated = client.put(
        f"/api/products/{product['id']}",
        headers=headers,
        json={"price_cents": 4000, "category": "Postres"},
    )
    assert updated.status_code == 200
    assert updated.json()["price_cents"] == 4000

    filtered = client.get("/api/products?category=postres", headers=headers)
    assert filtered.status_code == 200
    assert [p["name"] for p in filtered.json()] == ["Pastel"]

    searched = client.get("/api/products?search=past", headers=headers)
    assert len(searched.json()) == 1

    deleted = client.delete(f"/api/products/{product['id']}", headers=headers)
    assert deleted.status_code == 204
    active = client.get("/api/products", headers=headers).json()
    assert all(p["id"] != product["id"] for p in active)
    all_products = client.get("/api/products?include_inactive=true", headers=headers).json()
    assert any(p["id"] == product["id"] and p["active"] is False for p in all_products)


def test_product_validation(client, auth):
    headers = auth()["headers"]
    bad = client.post(
        "/api/products",
        headers=headers,
        json={"name": "Gratis", "category": "Otros", "price_cents": -1},
    )
    assert bad.status_code == 422
    missing = client.put("/api/products/9999", headers=headers, json={"price_cents": 100})
    assert missing.status_code == 404
