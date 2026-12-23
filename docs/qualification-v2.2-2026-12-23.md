# BoxPlotR v2.2 Qualification Record — 23 December 2026

This record documents Installation Qualification (IQ), Operational Qualification (OQ), Performance Qualification (PQ), statistical reference verification, and head-to-head memory/latency benchmarking for BoxPlotR v2.2 on branch `feat/v2.2-full-features`.

## Qualified Environment

- **Shiny Docker image:** `boxplotr:v2.2` (`rocker/shiny:latest`)
- **Runtime:** R `4.6.2 (2026-10-29)`, Shiny Server `1.5.26.1060` (Node.js `v24.24.0`), `shiny 1.16.1`, `ggplot2 4.0.5`, `readxl 1.6.0`, `beeswarm 0.4.0`, `vioplot 0.5.1`, `beanplot 1.3.1`, `RColorBrewer 1.1.3`, `sm 2.2.6.0`, `testthat 3.3.2`, `jsonlite 2.1.0`
- **MCP Docker image:** `boxplotr-mcp:v2.2` (`rocker/r-ver:4.5.1`)
- **Qualification harness:** `tests/run_iq_oq_pq.py`

## Installation Qualification (IQ) — PASS

- **IQ-01 Container health:** `running / healthy` using bundled `/opt/shiny-server/ext/node/bin/node` polling `/robots.txt` (avoids missing `curl` in `rocker/shiny:latest` and avoids reserving R worker slots).
- **IQ-02 Filesystem & privacy hygiene:** All v2.2 R modules present in `/srv/shiny-server/`; `.local`, `.git`, `.env`, and `.Rhistory` excluded by `.dockerignore`.
- **IQ-03 Package inventory:** All 10 required R packages verified present and loadable.
- **IQ-04 HTTP & SEO endpoints:** All 8 endpoints (`/`, 5 static guides, `/robots.txt`, `/sitemap.xml`) returned HTTP 200.

## Operational Qualification (OQ) — PASS

- **OQ-01 In-container R `testthat` suite:** All 5 test files passed inside `boxplotr:v2.2`, including:
  - 104+ v2.2 feature, parity, Shiny `testServer`, and standalone R-script execution assertions (`tests/test_v22_features.R`).
  - **282-case exhaustive log-scale & settings permutation matrix:** 180 log-scale permutations (`2 engines × 2 orientations × 5 plot modes × 3 whisker rules × 3 point overlays` with notches, varwidth, means+CI, paired/ref lines, `n=`, rotated labels, and significance brackets), 20 style-guide + clamped log-limit checks, 80 linear+log edge-dataset cases (negative values, constant columns, single group, small-$n$ fallback), and 2 negative-only log-scale validation rejections.
  - **Statistical precision checks ($10^{-12}$ tolerance):** Tukey/Spear/Altman quantiles, notches, outliers, Mean/SD/SEM/83%-90%-95% CIs, all 4×4 pairwise multiple-comparison combinations (`wilcox`/`t_test` × paired/unpaired × `BH`/`holm`/`bonferroni`/`none`), and omnibus Kruskal-Wallis, Welch ANOVA, Friedman, and Repeated-Measures ANOVA matched R reference implementations to $10^{-12}$.
- **OQ-02 Legacy WebSocket regression:** `tests/live_shiny_session.py --validate` passed (updated for Shiny Server `1.5.26` `/__token__` SockJS CSRF negotiation while remaining backward compatible).
- **OQ-03 Live WebSocket v2.2 & 9-format export verification:** Verified invalid-input recovery, tab auto-detect paste, ggplot2 boxplot with significance/paired/reference overlays, tidy long-format raincloud with hover inspector, Classic horizontal violin+box, and byte-verified downloads for **PDF**, **SVG**, **EPS**, **PNG (300 DPI)**, **TIFF (300 DPI LZW)**, **R script (`.R`)**, **Statistics CSV**, **Pairwise p-values CSV**, and **Settings JSON preset**.
- **OQ-04 Host regressions:** Analytics JS (`test_chemgrid_analytics.cjs`), Shiny admission (`admission.test.js`), SEO (`test_seo.py`), deployment sync (`test_deploy_sync.py`), Docker context (`test_docker_context.py`), and MCP v2.2 stdio (`test_v22_mcp.py`) all passed.
- **OQ-05 MCP Docker container OQ:** `boxplotr-mcp:v2.2` passed all 12 legacy HTTP CSV/TSV × PNG/SVG/PDF renders, transparent/unfilled SVG checks, injection rejection, v2.2 long-format raincloud/significance/summary-JSON PNG + notched/varwidth/CI/paired PDF HTTP checks (`tests/test_mcp_v22_container.py`), and 7/7 in-container worker/gateway tests.
- **OQ-06 Live Chromium Browser Visual OQ:** Zero console errors and zero `.shiny-output-error` elements on `http://127.0.0.1:3840/`; visual raincloud KDE tail trimming (`from = min, to = max`) and secondary-tab sidebar messaging were applied and re-verified.

## Performance Qualification (PQ) & v2.1 Comparison — PASS

- **PQ-01 HTTP latency (20 requests):** `p50 = 206.36 ms`, `p95 = 230.10 ms`, `max = 386.55 ms`.
- **PQ-02 Concurrent sessions (8 simultaneous WebSocket users):** `8/8` succeeded in `21.20 s` wall (init + long-format raincloud + pairwise significance + PDF & PNG downloads).
- **PQ-03 Large dataset stress (5,000 rows × 5 cols = 25,000 observations):** Rendered with pairwise stats in `909.67 ms`; PDF exported (`6,429 B`) in `601.61 ms`.
- **PQ-04 Stability & memory:** `115.2 MiB -> 350.4 MiB`, idle CPU `0.06%`, `running | healthy | 0 restarts`.

### Head-to-Head Container Comparison (Same `rocker/shiny:latest` Base)

| Metric | v2.1 (`master`) | v2.2 (`feat/v2.2-full-features`) |
| --- | ---: | ---: |
| Idle (before first R worker) | — | 28.4 MiB |
| After 1 session (R + `ggplot2` warm) | 267.0 MiB | **249.2 MiB** (`-17.8 MiB`) |
| After 8 concurrent sessions | 272.5 MiB | **254.2 MiB** (`-18.3 MiB`) |
| First `ggplot2` switch (warm worker) | 2,159.7 ms | **812.4 ms** (`2.6× faster`) |
| 8 concurrent sessions wall time | 5.26 s | 6.22 s |
