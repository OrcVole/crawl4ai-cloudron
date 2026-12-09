# Changelog

[1.0.7]

- Node.js 24.24.0 (upstream security release of 7 December 2026), used for Patchright's browser driver, which this package replaces with the official build.
- Node.js 26.15.0 (upstream security release of 7 December 2026) now also replaces Playwright's browser driver, which was 26.13.1 as upstream ships it.
- Base image cloudron/base 6.0.2 (Ubuntu security updates).

[1.0.6]

- Update Crawl4AI to 0.9.6, a security release that upstream says closes eleven coordinated-disclosure
  advisories: GHSA-qwxw-87g2-26vm (SSRF through URL userinfo in the TLS certificate fetch),
  GHSA-9xxj-3r64-qw54 (browser context shared between API callers), GHSA-8696-2734-9jqw (ReDoS gate bypass),
  GHSA-phmg-6873-j3gj (vulnerable Brotli decoder, CVE-2026-111497), GHSA-jfhw-vrxg-wpcw (memory exhaustion
  through markdown options), GHSA-8x85-mx8f-wj4v (unbounded sitemap index following, library only),
  GHSA-x4gh-gvcx-p9gp (declarative hooks kept on the pooled crawler), GHSA-3q59-v69g-m9vc (request size
  limit skipped chunked bodies), GHSA-363x-fqh9-cvp2 (TLS certificate fetch blocked the event loop),
  GHSA-2prc-jrcf-ccrm (rejected requests stayed in the monitor) and GHSA-7628-8pmq-4xhq (unbounded
  `screenshot_wait_for`). Updating is recommended.
- Changed default: the LLM provider is now `openai/gpt-6-luna` (was `openai/gpt-4o-mini`), because upstream
  reports that OpenAI shuts the older models down on 14 January 2027. Upstream also stops sending
  `temperature: 0.01` with LLM calls by default. A provider you set with `LLM_PROVIDER` or in
  `/app/data/config.override.yml` is unchanged.
- Requests are refused with an error, by upstream's design, when they set `browser_mode`, a list-form schema
  `type` that includes `regex`, or an unknown markdown generator option. Chunked request bodies over 10 MiB
  now get 413, and `screenshot_wait_for` is capped at 60 seconds.
- Upstream now gives each API caller its own browser context. All callers of this package use the same API
  token, so they count as one caller.
- Node.js in the browser drivers: Playwright's driver is 26.13.1 as upstream ships it, and Patchright's is
  raised from 24.22.1 to 24.22.3 (security release of 2026-11-10).
- msgpack, which nothing in the app imports, is no longer added to the image.
- The monitor pages now need an admin token. The token this package creates is one.
- Upstream's image also moves gunicorn from 26.2.0 to 27.0.1 and Redis from 8.10.2 to 8.12.0.
- Known: stopping or restarting soon after a start or after a crawl can take about 10 seconds longer, because
  the server does not stop in time and is cut off. In testing it came back healthy every time.

[1.0.5]

- Node.js 24.21.0 to 24.22.1 (security release: CVE-2026-111497 Brotli remote code execution, TLS hostname-verification bypasses, updated CA store)

[1.0.4]

- Base image cloudron/base 6.0.0 to 6.0.1: Ubuntu security updates, including the removal of the
  compromised eMudhra emSign ECC Root CA - G3 from the trusted certificates.

[1.0.3]

- Base image cloudron/base 5.1.0 to 6.0.0 (Ubuntu 26.04). Python is still upstream's own 3.12
  (shipped with the image, not the base's), the browser is still Playwright's Chromium, and the
  package uses no Node from the base (base 6 has none). Chromium's system libraries come from
  Playwright's own installer, which supports this Ubuntu release.
- Update Crawl4AI to 0.9.5, a security release that closes six advisories in how the server
  handles untrusted request bodies: a server-side request forgery path through the cache freshness
  check, page JavaScript injection through `css_selector` and `wait_for`, a caller-chosen model in
  `CosineStrategy` (not installed in this package), ReDoS through caller-supplied regexes, unbounded
  delay fields, and Chromium launched with certificate checks off. Updating is recommended.
- Pages with an invalid or self-signed TLS certificate are now refused, as the package's settings
  always intended; before this release Chromium ignored certificate errors regardless.
- Requests that set a regex pattern, a JavaScript `wait_for` or a `CosineStrategy` model name are now
  refused with an error, by upstream's design.
- Crawl4AI 0.9.5 prints a short Crawl4AI Cloud notice in the app log; it makes no network calls.
  Adding `export CRAWL4AI_NO_CLOUD_NOTICE=1` to `/app/data/env` hides it.

[1.0.2]

- Bump three of upstream's own bundled Python packages to close known HIGH-severity CVEs:
  PyJWT (CVE-2026-32597, CVE-2026-48526), msgpack (GHSA-6v7p-g79w-8964), and setuptools
  (CVE-2025-47273). PyJWT is not reachable in this package regardless, since JWT auth is forced
  off; the others get the same fix out of caution.
- Remove pip from the runtime image. Nothing in the running app uses it, and its own vendored
  copies of msgpack and setuptools still carried the fixed CVEs, so scanners kept reporting them.
  The image now has no known fixable HIGH or CRITICAL issue in its own Python packages; what
  remains is inherited unchanged from the Cloudron base image.

[1.0.1]

- Update Crawl4AI to 0.9.4, a security release: it closes two SSRF paths that bypassed the
  server's egress controls, and a trust-boundary bypass that could expose server environment
  variables to an API client. Updating is recommended.
- The app icon is now Crawl4AI's own mark, taken from the project's wordmark, replacing a
  placeholder.
- The store listing now shows a real screenshot instead of a placeholder.
- Rebuilt on `cloudron/base:5.1.0` (was `5.0.0`); no functional change, a newer Ubuntu 24.04 point
  release with more OS security patches.

[1.0.0]

- Initial package, wrapping Crawl4AI 0.9.3.
- Web crawling and extraction API: fetch a page with a real headless browser and get back
  Markdown, HTML, a screenshot, a PDF, or structured extraction. Also exposes an MCP endpoint for
  AI agent tools.
- Every request requires an API token, generated automatically at first start.
- The browser's own page sandbox cannot run inside a Cloudron container and is disabled; the API
  token, a default refusal of addresses on your server's own network, and disabled scripting
  hooks are the compensating protections. See the package README for the full reasoning.
- Concurrent page crawls capped at 10 by default (upstream's own default is 40), sized to the
  package's 2 GiB memory limit; both can be raised together.
- No persistent state beyond the API token: nothing else needs backing up.
- Includes software developed by UncleCode as part of the Crawl4AI project, Apache-2.0 with an
  attribution requirement (see NOTICE).
