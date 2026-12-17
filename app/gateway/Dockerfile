FROM python:3.12-alpine
COPY reports/windows-root-cas.pem /tmp/windows-root-cas.pem
RUN cp /etc/ssl/certs/ca-certificates.crt /tmp/ca-certificates.crt \
    && cat /tmp/windows-root-cas.pem >> /etc/ssl/certs/ca-certificates.crt \
    && apk upgrade --no-cache sqlite-libs \
    && mv /tmp/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt \
    && rm /tmp/windows-root-cas.pem
WORKDIR /app
COPY app/requirements.txt /app/requirements.txt
RUN addgroup -S app && adduser -S -G app -H app \
    && pip install --trusted-host pypi.org --trusted-host files.pythonhosted.org --no-cache-dir -r /app/requirements.txt
COPY app/__init__.py app/common.py /app/app/
COPY app/gateway/main.py /app/app/gateway.py
ENV PYTHONPATH=/app
USER app
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health')"
CMD ["uvicorn", "app.gateway:app", "--host", "0.0.0.0", "--port", "8000"]
