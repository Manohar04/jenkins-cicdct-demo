import os
import httpx

BASE_URL = os.getenv("DEPLOYED_BASE_URL", "http://127.0.0.1:8010")

def test_user_contract():
    r = httpx.get(f"{BASE_URL}/users", timeout=5)
    assert r.status_code == 200
    for user in r.json():
        assert set(("id", "name", "email")) <= set(user)

def test_product_contract():
    r = httpx.get(f"{BASE_URL}/products", timeout=5)
    assert r.status_code == 200
    for product in r.json():
        assert set(("id", "name", "price")) <= set(product)
