# syntax=docker/dockerfile:1.7

# ==============================================================================
# Stage 1: Builder - Compile Python dependencies into an isolated /opt/venv
# ==============================================================================
FROM python:3.12-slim AS builder

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential \
        libpq-dev \
        unixodbc-dev \
        gettext \
    && rm -rf /var/lib/apt/lists/*

RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

WORKDIR /build
COPY requirements.txt .

RUN --mount=type=cache,target=/root/.cache/pip \
    pip install --upgrade pip setuptools wheel \
    && pip install -r requirements.txt


# ==============================================================================
# Stage 2: Runtime - Minimal production image for Django ASGI & Huey workers
# ==============================================================================
FROM python:3.12-slim AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" \
    DJANGO_SETTINGS_MODULE=setup.settings

RUN apt-get update && apt-get install -y --no-install-recommends \
        libpq5 \
        unixodbc \
        gettext \
        curl \
        tini \
    && rm -rf /var/lib/apt/lists/*

# Create non-root user
RUN groupadd --gid 1000 appgroup \
    && useradd --uid 1000 --gid 1000 --create-home --shell /bin/bash appuser

# Copy virtualenv from builder
COPY --from=builder /opt/venv /opt/venv

WORKDIR /app

# Copy application source (Windows binaries in bin/ are excluded via .dockerignore)
COPY --chown=appuser:appgroup . .

# Prepare runtime directories
RUN mkdir -p /app/data/log /app/staticfiles /app/media \
    && chown -R appuser:appgroup /app/data /app/staticfiles /app/media

USER appuser

EXPOSE 8008

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD python -c "import os, socket; s = socket.create_connection(('127.0.0.1', int(os.environ.get('APP_PORT', 8008))), timeout=3); s.close()" || exit 1

ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["python", "manage.py", "rundaphne", "-p", "8008"]
