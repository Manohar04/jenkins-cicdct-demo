import os
import pytest
import httpx

BASE_URL = os.getenv("DEPLOYED_BASE_URL", "http://127.0.0.1:8010")

@pytest.mark.integration
def test_gateway_health():
    r = httpx.get(f"{BASE_URL}/health", timeout=5)
    assert r.status_code == 200
    assert r.json()["status"] == "healthy"

@pytest.mark.integration
def test_gateway_business_routes():
    users = httpx.get(f"{BASE_URL}/users", timeout=5)
    products = httpx.get(f"{BASE_URL}/products", timeout=5)
    assert users.status_code == 200
    assert products.status_code == 200
    assert users.json()
    assert products.json()
