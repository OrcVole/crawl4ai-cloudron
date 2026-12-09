# syntax=docker/dockerfile:1
#
# Build shape per docs/decisions/0001-build-shape.md: copy upstream's self-contained Python
# runtime, application source and Playwright browsers onto the Cloudron base image, unmodified,
# then let Playwright install Chromium's system libraries for this base's Ubuntu release. Proven
# in gate 0's build-shape probe (evidence/GATE0-VERDICT.md, finding 7): the copied tree launched
# Chromium and crawled a real page as uid 1000, read-only root, 64 MiB /dev/shm.

# ARG documents which upstream release this digest was resolved from. The build is pinned by
# DIGEST, not by this ARG or a tag: Docker Hub tags can be reassigned, so the digest below was
# resolved from the v0.9.6 GitHub release (a security release) with skopeo on 2026-11-28.
ARG C4AI_VERSION=0.9.6

# Stage 1: upstream's own image. Source of /usr/local (Python 3.12.16 + the crawl4ai package),
# /app (the API server), and the Playwright browser cache.
FROM docker.io/unclecode/crawl4ai@sha256:4603d7c4d69769673dfa1214fa9abbcac2a874d4d9af07d784782af528b65c68 AS upstream

# Official Node.js 24.24.0 (security release 2026-12-07) from nodejs.org, checked against the release's SHASUMS256.txt,
# whose signature was verified with the Node release keys (estate evidence). Same paths as the official Docker image.
# Source of Patchright's replacement driver node.
FROM docker.io/cloudron/base:6.0.2@sha256:3b2c72e405f6e04abd52d22fc285e08710df9e6bdaef3c1850b0c27f00d5bc7b AS officialnode
ARG NODE_VERSION=24.24.0
ARG NODE_SHA256=e18f625c59096773a08eabc889e41a9b44a265478ca3ad36441b66f8216dde17
RUN set -eux; curl -fsSL -o /tmp/node.tar.xz "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-x64.tar.xz"; \
    echo "${NODE_SHA256}  /tmp/node.tar.xz" | sha256sum -c -; \
    tar -xJf /tmp/node.tar.xz -C /usr/local --strip-components=1 --no-same-owner; rm /tmp/node.tar.xz; \
    /usr/local/bin/node --version

# Official Node.js 26.15.0 (security release 2026-12-07), same method and checks as the 24.24.0 stage above.
# Source of Playwright's replacement driver node (Playwright's driver runs on the 26 line).
FROM docker.io/cloudron/base:6.0.2@sha256:3b2c72e405f6e04abd52d22fc285e08710df9e6bdaef3c1850b0c27f00d5bc7b AS officialnode26
ARG NODE_VERSION=26.15.0
ARG NODE_SHA256=8cca2e7a67e8e7d21ba7929638b18c5ad1c77a3229c1105b687dd1522b7c3fc6
RUN set -eux; curl -fsSL -o /tmp/node.tar.xz "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-x64.tar.xz"; \
    echo "${NODE_SHA256}  /tmp/node.tar.xz" | sha256sum -c -; \
    tar -xJf /tmp/node.tar.xz -C /usr/local --strip-components=1 --no-same-owner; rm /tmp/node.tar.xz; \
    /usr/local/bin/node --version

# Stage 2: the Cloudron base image. This is the ONLY stage that ships.
# 6.0.2 (Ubuntu 26.04, glibc 2.43; an Ubuntu snapshot refresh over 6.0.1, resolved with skopeo on
# 2026-12-09; 6.0.1 was the security patch of 2026-10-21 over 6.0.0). Moved from 5.1.0 by
# estate/doctrine/base-6-migration.md. crawl4ai uses none of the base's own runtimes: Python comes
# from the upstream image (copied under /usr/local, ahead of the base's python3.14 on PATH), and the
# package never used the base's Node (base 6 has none, so nothing changes there).
FROM docker.io/cloudron/base:6.0.2@sha256:3b2c72e405f6e04abd52d22fc285e08710df9e6bdaef3c1850b0c27f00d5bc7b

ARG C4AI_VERSION
LABEL org.opencontainers.image.version="${C4AI_VERSION}" \
      org.opencontainers.image.source="https://github.com/OrcVole/crawl4ai-cloudron"

# No name clashes: the base's /usr/local/bin holds only gosu (base 6 has no Node at all).
# Upstream's python3 therefore becomes the
# python3 this image runs, which is intended (docs/decisions/0001-build-shape.md).
COPY --from=upstream /usr/local/bin/       /usr/local/bin/
COPY --from=upstream /usr/local/lib/       /usr/local/lib/
COPY --from=upstream /usr/local/include/   /usr/local/include/
COPY --from=upstream /app/                 /app/code/c4ai/
COPY --from=upstream /home/appuser/.cache/ms-playwright/ /app/code/ms-playwright/

ENV PLAYWRIGHT_BROWSERS_PATH=/app/code/ms-playwright \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

# Chromium's system libraries (playwright install-deps resolves them for this base's Ubuntu
# release) and redis-server. No crawl4ai/Python packages are (re)installed; upstream's site-
# packages under /usr/local/lib came across in the COPY above unchanged.
RUN set -eux; \
    ldconfig; \
    apt-get update; \
    /usr/local/bin/python3 -m playwright install-deps chromium; \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends redis-server; \
    rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*; \
    redis-server --version

# --- Deliberate exception to "unmodified" above (docs/decisions/0001-build-shape.md): a trivy
# scan comparing this image against bare cloudron/base:5.1.0 (2026-09-23) found every CRITICAL
# inherited unmodified from the base (unreachable: node-tar and Go stdlib TLS binaries we never
# invoke), but three of upstream's own frozen Python packages carried real, fixed HIGH CVEs --
# PyJWT (CVE-2026-32597, CVE-2026-48526), msgpack (GHSA-6v7p-g79w-8964), setuptools
# (CVE-2025-47273). PyJWT is unreachable here too (start.sh forces security.jwt_enabled=False,
# so nothing calls it), but the fix is one line and safe: bump in place, don't wait for upstream's
# next image. Pure-Python packages only, no native rebuild risk; the build gate below still fails
# the build if this broke anything. msgpack left this line in 1.0.6: upstream's 0.9.6 image carries
# it only inside pip (removed below) and nothing imports it.
#
# pip itself is then removed. Nothing at runtime calls it (crawl4ai's own "pip install ..." strings
# are error-message hints only), and its vendored copies (pip/_vendor/vendor.txt lists msgpack
# 1.1.2 and setuptools 70.3.0) kept the fixed CVEs visible to scanners after the real packages were
# bumped. A package manager in a read-only runtime image is dead weight anyway.
RUN /usr/local/bin/python3 -m pip install --no-cache-dir --upgrade \
    "PyJWT>=2.13.0" "setuptools>=78.1.1" \
 && /usr/local/bin/python3 -m pip uninstall -y pip \
 && ! /usr/local/bin/python3 -c "import pip" 2>/dev/null \
 && ! ls /usr/local/bin/pip* 2>/dev/null

# --- Node.js in the browser drivers: Playwright and Patchright each bundle their own node in driver/.
# Upstream 0.9.6 ships Playwright's driver on Node 26.13.1 (security release 2026-11-10) and Patchright's on 24.22.1.
# Both are replaced with the official 7 December 2026 security releases: Playwright's with 26.15.0 (stage
# "officialnode26"), Patchright's with 24.24.0 (stage "officialnode"). The build fails unless each driver reports
# exactly the expected version, so an upstream change here is looked at rather than silently overridden.
COPY --from=officialnode   /usr/local/bin/node /tmp/node-official
COPY --from=officialnode26 /usr/local/bin/node /tmp/node-official26
RUN set -eu; \
    sp=/usr/local/lib/python3.12/site-packages; \
    for d in playwright patchright; do \
      [ -f "$sp/$d/driver/node" ] || { echo "FATAL: $sp/$d/driver/node missing"; exit 1; }; \
    done; \
    install -m 0755 /tmp/node-official "$sp/patchright/driver/node"; \
    install -m 0755 /tmp/node-official26 "$sp/playwright/driver/node"; \
    for pair in playwright:v26.15.0 patchright:v24.24.0; do \
      d=${pair%:*}; want=${pair#*:}; got="$("$sp/$d/driver/node" --version)"; \
      [ "$got" = "$want" ] || { echo "FATAL: $d driver node is $got, expected $want"; exit 1; }; \
      echo "gate: $d driver node $got"; \
    done; \
    rm -f /tmp/node-official /tmp/node-official26

# --- Build gate: fail the BUILD, not the first boot, if the copied tree does not import or the
# server module does not construct. Mirrors wger's build-shape gate (docs/decisions/0001).
RUN /usr/local/bin/python3 -c "import crawl4ai, playwright; from crawl4ai.__version__ import __version__ as v; print('crawl4ai', v, 'import OK')"

# --- Library gate (base-6-migration.md step 6b): every ELF file Chromium, its headless shell and
# Playwright's bundled driver ship must resolve every shared library in THIS image. Measured
# 2026-10-16: the only unresolved names anywhere in /usr/local and the browser cache were Python's
# optional _tkinter (libtcl8.6, libtk8.6) and nis (libnsl.so.2) extensions, which neither base 5.1.0
# nor base 6.0.0 resolved, so they are not regressions and are not used.
RUN set -eu; \
    bad=0; \
    for f in $(find /app/code/ms-playwright /usr/local/lib/python3.12/site-packages/playwright/driver -type f \( -name '*.so' -o -name '*.so.*' -o -perm -u+x \)); do \
      head -c4 "$f" | grep -q ELF || continue; \
      if ldd "$f" 2>/dev/null | grep -q 'not found'; then echo "UNRESOLVED in $f:"; ldd "$f" | grep 'not found'; bad=1; fi; \
    done; \
    [ "$bad" = 0 ] && echo "ldd gate ok: browser binaries and Playwright driver fully resolved"

# --- Runtime gate: launch headless Chromium through the server's own library path and load a local
# file (no network). The bind mount keeps the gate script out of the shipped image.
RUN --mount=type=bind,source=test/chromium-gate.py,target=/tmp/chromium-gate.py \
    HOME=/tmp/gate-home CRAWL4AI_NO_CLOUD_NOTICE=1 /usr/local/bin/python3 /tmp/chromium-gate.py; \
    rm -rf /tmp/gate-home

# Package config (docs/decisions/0005): upstream's own config.yml loader reads
# /app/code/c4ai/config.yml relative to server.py, so that path becomes a symlink into the
# writable effective-config location start.sh writes to on every boot. Upstream's original file
# ships alongside, untouched, as the base start.sh's defaults are derived from.
RUN mv /app/code/c4ai/config.yml /app/code/config.upstream.yml && \
    ln -s /run/crawl4ai/config.yml /app/code/c4ai/config.yml

COPY config.defaults.yml   /app/code/config.defaults.yml
COPY start.sh              /app/code/start.sh
COPY supervisor/supervisord.conf          /app/code/supervisor/supervisord.conf
COPY supervisor/fatal-exit-listener.py    /app/code/supervisor/fatal-exit-listener.py
COPY supervisor/conf.d/                   /app/code/supervisor/conf.d/
COPY NOTICE                               /app/code/NOTICE

RUN chmod 0755 /app/code/start.sh

WORKDIR /app/code

# No ENTRYPOINT: it breaks Cloudron debug mode. start.sh runs as root to create/chown writable
# paths and seed the API token, then hands off to supervisord, which runs every program as
# `cloudron`.
CMD ["/app/code/start.sh"]
