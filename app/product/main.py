from fastapi import HTTPException
from app.common import create_app

app = create_app("Product Service")
PRODUCTS = {
    101: {"id": 101, "name": "Laptop", "price": 999.0},
    102: {"id": 102, "name": "Keyboard", "price": 79.0},
}

@app.get("/products")
def list_products():
    return list(PRODUCTS.values())

@app.get("/products/{product_id}")
def get_product(product_id: int):
    if product_id not in PRODUCTS:
        raise HTTPException(status_code=404, detail="Product not found")
    return PRODUCTS[product_id]
