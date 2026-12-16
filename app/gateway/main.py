import os
import httpx
from fastapi import HTTPException
from app.common import create_app

app = create_app("API Gateway")
USER_URL = os.getenv("USER_SERVICE_URL", "http://user-service:8001")
PRODUCT_URL = os.getenv("PRODUCT_SERVICE_URL", "http://product-service:8002")
ORDER_URL = os.getenv("ORDER_SERVICE_URL", "http://order-service:8003")

@app.get("/")
def root():
    return {"service": "api-gateway", "links": ["/users", "/products", "/orders", "/health", "/metrics"]}

@app.get("/users")
def users():
    with httpx.Client(timeout=3) as client:
        r = client.get(f"{USER_URL}/users")
    r.raise_for_status()
    return r.json()

@app.get("/users/{user_id}")
def user_by_id(user_id: int):
    with httpx.Client(timeout=3) as client:
        r = client.get(f"{USER_URL}/users/{user_id}")
    if r.status_code == 404:
        raise HTTPException(404, "User not found")
    r.raise_for_status()
    return r.json()

@app.get("/products")
def products():
    with httpx.Client(timeout=3) as client:
        r = client.get(f"{PRODUCT_URL}/products")
    r.raise_for_status()
    return r.json()

@app.get("/orders")
def orders():
    with httpx.Client(timeout=3) as client:
        r = client.get(f"{ORDER_URL}/orders")
    r.raise_for_status()
    return r.json()
