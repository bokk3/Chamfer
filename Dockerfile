# syntax=docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e

# =============================================================================
# Stage 1 - Build React / Vite / Three.js Frontend SPA
# =============================================================================
FROM node:22-slim@sha256:c88745c2d38bc82ba20d2bdfdb18423b1d2b8968dbcfc6dbae140044ed14b31e AS frontend-builder

WORKDIR /build/frontend
COPY frontend/package.json frontend/package-lock.json ./
RUN npm ci --no-audit --no-fund

COPY frontend/ ./
COPY brand/ /build/brand/
RUN npm run build


FROM python:3.12-slim-trixie@sha256:df5f432ededef71dda688441d1e57f631b2427541ac6cce5cf65da41745d3f76 AS backend-builder

COPY --from=ghcr.io/astral-sh/uv:0.10.9@sha256:10902f58a1606787602f303954cea099626a4adb02acbac4c69920fe9d278f82 /uv /usr/local/bin/uv
WORKDIR /app/backend
ENV UV_LINK_MODE=copy UV_PYTHON_DOWNLOADS=never
COPY backend/pyproject.toml backend/uv.lock ./
RUN uv sync --locked --no-dev --no-install-project

FROM backend-builder AS runtime-files
RUN apt-get update && apt-get install -y --no-install-recommends \
      fonts-dejavu-core libgl1 libglu1-mesa libgomp1 libsm6 libspatialindex8 \
      libx11-6 libxext6 libxrender1 \
    && rm -rf /var/lib/apt/lists/*
COPY scripts/stage-python-runtime.sh /tmp/stage-python-runtime.sh
RUN bash /tmp/stage-python-runtime.sh
ARG CHAMFER_VERSION
COPY VERSION /app/VERSION
RUN if [ -n "$CHAMFER_VERSION" ]; then printf '%s\n' "$CHAMFER_VERSION" > /app/VERSION; fi

# Optional workshop executables still use their original Debian package environment.
FROM python:3.12-slim-bookworm@sha256:632b142d1919e68b62ff253ce73cec78dc0ea7ae7809f096f50e36311ac3d0b2 AS workshop
ARG INSTALL_FEM=0
ARG INSTALL_SLICER=0
ARG INSTALL_FREECAD=0

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates \
      curl \
      fonts-dejavu-core \
      libexpat1 \
      libfontconfig1 \
      libfreetype6 \
      libgl1 \
      libglu1-mesa \
      libgomp1 \
      libsm6 \
      libspatialindex6 \
      libx11-6 \
      libxext6 \
      libxrender1 \
    && if [ "$INSTALL_FEM" = "1" ]; then \
         apt-get install -y --no-install-recommends gmsh calculix-ccx; \
       fi \
    && if [ "$INSTALL_SLICER" = "1" ]; then \
         apt-get install -y --no-install-recommends prusa-slicer; \
       fi \
    && if [ "$INSTALL_FREECAD" = "1" ]; then \
         apt-get install -y --no-install-recommends freecad-python3; \
       fi \
    && rm -rf /var/lib/apt/lists/*

RUN useradd --create-home --uid 1000 chamfer \
    && install -d -o chamfer -g chamfer /app/data
COPY --from=backend-builder /app/backend/.venv /app/backend/.venv
COPY --from=runtime-files /app/VERSION /app/VERSION
COPY backend/app /app/backend/app
COPY --from=frontend-builder /build/frontend/dist /app/frontend/dist
COPY brand /app/brand
USER chamfer
WORKDIR /app/backend
ENV PATH="/app/backend/.venv/bin:${PATH}" PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 \
    CHAMFER_IN_CONTAINER=1 HOST=0.0.0.0 PORT=8000 DATA_DIR=/app/data
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=25s --retries=3 \
    CMD ["/app/backend/.venv/bin/python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/api/health', timeout=4).close()"]
ENTRYPOINT ["/app/backend/.venv/bin/python", "-m", "uvicorn"]
CMD ["app.main:app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers"]

FROM gcr.io/distroless/cc-debian13:nonroot@sha256:147226966a55b5d45e282d5c504872f2b0abcc2ef2a3a7eba44f8e175f872bdd AS runtime
ARG CHAMFER_VERSION=0.8.0
LABEL org.opencontainers.image.title="Chamfer" \
      org.opencontainers.image.version="${CHAMFER_VERSION}" \
      org.opencontainers.image.description="Local-first CAD, CAM, 3D-Print & Shopfloor QC platform" \
      org.opencontainers.image.source="https://github.com/bokk3/Chamfer"
COPY --from=runtime-files /runtime/ /
COPY --from=backend-builder /app/backend/.venv /app/backend/.venv
COPY --from=runtime-files /app/VERSION /app/VERSION
COPY --from=runtime-files --chown=65532:65532 /app/data/ /app/data/
COPY backend/app /app/backend/app
COPY --from=frontend-builder /build/frontend/dist /app/frontend/dist
COPY brand /app/brand
USER nonroot:nonroot
WORKDIR /app/backend
ENV PATH="/app/backend/.venv/bin:/usr/local/bin:/usr/bin:/bin" \
    LD_LIBRARY_PATH=/usr/local/lib \
    PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 \
    MPLCONFIGDIR=/tmp/chamfer-matplotlib XDG_CACHE_HOME=/tmp/chamfer-cache \
    CHAMFER_IN_CONTAINER=1 HOST=0.0.0.0 PORT=8000 DATA_DIR=/app/data
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=25s --retries=3 \
    CMD ["/app/backend/.venv/bin/python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/api/health', timeout=4).close()"]
ENTRYPOINT ["/app/backend/.venv/bin/python", "-m", "uvicorn"]
CMD ["app.main:app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers"]
