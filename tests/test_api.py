from fastapi.testclient import TestClient
from app.user.main import app as user_app
from app.product.main import app as product_app
from app.order.main import app as order_app

def test_user_health_and_list():
    c = TestClient(user_app)
    assert c.get("/health").status_code == 200
    assert c.get("/ready").json()["status"] == "ready"
    assert len(c.get("/users").json()) == 2

def test_metrics_include_request_count_and_latency():
    c = TestClient(user_app)
    before = c.get("/metrics").text
    c.get("/health")
    after = c.get("/metrics").text

    def metric_value(payload, name, labels):
        for line in payload.splitlines():
            if line.startswith(name + "{"):
                label_set, value = line.split("} ", 1)
                if all(f'{key}="{expected}"' in label_set for key, expected in labels.items()):
                    return float(value)
        return 0.0

    request_labels = {"method": "GET", "path": "/health", "service": "User Service", "status": "200"}
    latency_labels = {"method": "GET", "path": "/health", "service": "User Service"}
    assert metric_value(after, "http_requests_total", request_labels) == metric_value(
        before, "http_requests_total", request_labels
    ) + 1
    assert metric_value(after, "http_request_duration_seconds_count", latency_labels) == metric_value(
        before, "http_request_duration_seconds_count", latency_labels
    ) + 1

def test_product_lookup():
    c = TestClient(product_app)
    assert c.get("/products/101").json()["name"] == "Laptop"
    assert c.get("/products/999").status_code == 404

def test_order_validation():
    c = TestClient(order_app)
    r = c.post("/orders", json={"user_id": 1, "product_id": 101, "quantity": 0})
    assert r.status_code == 400
