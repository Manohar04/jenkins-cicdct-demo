import os
import httpx
from fastapi import HTTPException
from app.common import create_app

app = create_app("Order Service")
USER_URL = os.getenv("USER_SERVICE_URL", "http://user-service:8001")
PRODUCT_URL = os.getenv("PRODUCT_SERVICE_URL", "http://product-service:8002")
ORDERS = [
    {"id": 5001, "user_id": 1, "product_id": 101, "quantity": 1, "status": "confirmed"}
]

@app.get("/orders")
def list_orders():
    return ORDERS

@app.post("/orders")
def create_order(payload: dict):
    user_id = payload.get("user_id")
    product_id = payload.get("product_id")
    quantity = payload.get("quantity", 1)
    if not isinstance(quantity, int) or quantity < 1:
        raise HTTPException(400, "quantity must be a positive integer")
    with httpx.Client(timeout=3) as client:
        u = client.get(f"{USER_URL}/users/{user_id}")
        p = client.get(f"{PRODUCT_URL}/products/{product_id}")
    if u.status_code == 404 or p.status_code == 404:
        raise HTTPException(400, "Unknown user or product")
    u.raise_for_status()
    p.raise_for_status()
    order = {"id": 5000 + len(ORDERS) + 1, "user_id": user_id, "product_id": product_id, "quantity": quantity, "status": "confirmed"}
    ORDERS.append(order)
    return order
