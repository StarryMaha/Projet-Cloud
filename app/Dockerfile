# Phase 13 — Docker image for the LDAP Manager web application.
# Build context: the app/ directory.

FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    LDAP_HOST=ldap.example.com \
    LDAP_PORT=636 \
    LDAP_CA_CERT=/etc/ssl/certs/ldap-ca.crt \
    SESSION_DIR=/app/.sessions \
    AUDIT_DB=/app/audit.db \
    APP_PORT=5000

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir --upgrade pip \
 && pip install --no-cache-dir -r requirements.txt

COPY app.py ldap_client.py audit.py ./
COPY templates/ ./templates/
COPY static/ ./static/

# Run as an unprivileged user; writable dirs for Flask-Session + SQLite audit DB.
RUN useradd --create-home --uid 10001 appuser \
 && mkdir -p /app/.sessions \
 && touch /app/audit.db \
 && chown -R appuser:appuser /app

USER appuser

EXPOSE 5000

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD python -c "import urllib.request,sys; r=urllib.request.urlopen('http://127.0.0.1:5000/health',timeout=3); sys.exit(0 if r.status==200 else 1)"

CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "2", "--timeout", "60", "app:app"]
