import logging
import os
from fastapi import FastAPI, Response
from prometheus_client import CONTENT_TYPE_LATEST, CollectorRegistry, generate_latest

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")

def create_app(title: str, version: str = "1.0.0") -> FastAPI:
    app = FastAPI(title=title, version=version)

    @app.get("/health")
    def health():
        return {"status": "healthy", "service": title, "version": os.getenv("APP_VERSION", version)}

    @app.get("/ready")
    def ready():
        return {"status": "ready", "service": title}

    @app.get("/metrics")
    def metrics():
        registry = CollectorRegistry()
        from prometheus_client import ProcessCollector
        registry.register(ProcessCollector(registry=registry))
        return Response(content=generate_latest(registry), media_type=CONTENT_TYPE_LATEST)

    return app
