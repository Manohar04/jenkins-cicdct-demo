import logging
import os
import time
from fastapi import FastAPI, Request, Response
from prometheus_client import (
    CONTENT_TYPE_LATEST,
    CollectorRegistry,
    Counter,
    Histogram,
    ProcessCollector,
    generate_latest,
)

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")

def create_app(title: str, version: str = "1.0.0") -> FastAPI:
    app = FastAPI(title=title, version=version)
    registry = CollectorRegistry()
    ProcessCollector(registry=registry)
    request_count = Counter(
        "http_requests_total",
        "Total HTTP requests",
        ("service", "method", "path", "status"),
        registry=registry,
    )
    latency = Histogram(
        "http_request_duration_seconds",
        "HTTP request duration in seconds",
        ("service", "method", "path"),
        registry=registry,
    )

    @app.middleware("http")
    async def record_request(request: Request, call_next):
        started = time.perf_counter()
        status = "500"
        try:
            response = await call_next(request)
            status = str(response.status_code)
            return response
        finally:
            route = request.scope.get("route")
            path = route.path if route else "unmatched"
            request_count.labels(title, request.method, path, status).inc()
            latency.labels(title, request.method, path).observe(time.perf_counter() - started)

    @app.get("/health")
    def health():
        return {"status": "healthy", "service": title, "version": os.getenv("APP_VERSION", version)}

    @app.get("/ready")
    def ready():
        return {"status": "ready", "service": title}

    @app.get("/metrics")
    def metrics():
        return Response(content=generate_latest(registry), media_type=CONTENT_TYPE_LATEST)

    return app
