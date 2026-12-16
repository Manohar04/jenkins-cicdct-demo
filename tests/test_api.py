from fastapi.testclient import TestClient
from app.user.main import app as user_app
from app.product.main import app as product_app
from app.order.main import app as order_app

def test_user_health_and_list():
    c = TestClient(user_app)
    assert c.get("/health").status_code == 200
    assert c.get("/ready").json()["status"] == "ready"
    assert len(c.get("/users").json()) == 2

def test_product_lookup():
    c = TestClient(product_app)
    assert c.get("/products/101").json()["name"] == "Laptop"
    assert c.get("/products/999").status_code == 404

def test_order_validation():
    c = TestClient(order_app)
    r = c.post("/orders", json={"user_id": 1, "product_id": 101, "quantity": 0})
    assert r.status_code == 400
