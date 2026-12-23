# Release Notes — BoxPlotR v2.2.0

**Release date:** 23 December 2026  
**Branch:** `feat/v2.2-full-features`

BoxPlotR v2.2.0 delivers full feature parity between the Classic (Base R) and Modern (`ggplot2`) rendering engines, adds built-in pairwise multiple-comparison statistics, introduces raincloud and hybrid violin plots, expands data import and publication-export workflows, upgrades the MCP server with structured summary statistics, and adds a formal Docker IQ / OQ / PQ qualification suite.

---

## Highlights

### 1. Classic & Modern (`ggplot2`) Parity and Hardening Fixes
* **Variable Box Widths (`varwidth`):** Now scales box widths proportionally to $\sqrt{n}/\max(\sqrt{n})$ in `ggplot2` (previously ignored under `stat = "identity"`).
* **Engine Parity:** `Rotate sample names`, `Minimum number of data points` fallback, and multi-colour `Point colour(s)` recycling now work consistently in both Classic R and `ggplot2`.
* **Point Transparency Direction:** Fixed inverted transparency in `BoxPlotR_functions.R` so `0%` is opaque and `99%` is transparent across all modes.
* **Negative-Value & Log-Scale Hardening:**
  * Fixed `n=` annotation placement on all-negative datasets in `ggplot2`.
  * Hardened `BoxPlotR_plot.R` and `MyVioplot.R` for logarithmic axes: log-space kernel density for Classic violin & raincloud plots, clamping non-positive custom limits and skewed Mean CI lower bounds, filtering non-positive reference lines, stripping `<= 0` observations when positive data exists, and surfacing a clean `shiny::validate()` message if all values are `<= 0`.
  * Hardened Classic `beanplot` and `vioplot` against constant-value (zero-variance) columns.
  * Eliminated unused `scale_color_manual` warnings on `ggplot2 4.0.5`.
* **Figure Legend & UI Accuracy:** Updated legend wording from `"crosses"` to `"red diamonds"`, added descriptions for notches, raw points, paired lines, reference lines, log10 scaling, raincloud plots, and pairwise statistical tests; fixed broken Wikipedia `href=:` link, updated software citations, and updated the MCP `tools/list` example to wide format.

### 2. Statistical Analysis & Publication Overlays
* **Pairwise Significance Tests & Brackets:** Mann-Whitney U / Wilcoxon signed-rank and Welch / Paired $t$-tests with Benjamini-Hochberg (FDR), Holm, Bonferroni, or unadjusted $p$-values; omnibus Kruskal-Wallis / Welch ANOVA (unpaired, $k \ge 3$) and **Friedman / Repeated-Measures ANOVA** (paired, $k \ge 3$). All formulas verified to $10^{-12}$ against R's built-in reference functions.
* **Raincloud Plots & Violin + Boxplot Hybrid:** Trimmed half-violin KDE + nested mini-boxplot + jittered observations, plus optional nested boxplot inside standard violins.
* **Paired Connecting Lines & Reference Lines:** Connect matched rows across groups and add labelled dashed reference/threshold lines.
* **Extended Summary Table & Interactive Hover Inspector:** Added Min, Max, IQR, SD, SEM, Outliers ($n$), and Mean CI bounds with CSV download, plus hover inspection of group metrics, nearest observation, row index, and outlier status.

### 3. Data Import, Accessibility & Export Ergonomics
* **Tidy Long-Format Data & Multi-Sheet Excel:** Toggle between wide and long (`Group + Value` + optional `Subgroup`) formats, select any Excel worksheet, auto-detect paste delimiters, and subset/sort groups (`original`, `median`, `mean`, `alphabetical`, `custom`).
* **Colorblind-Safe Palettes & Picker:** Built-in Okabe-Ito, Viridis, Paul Tol Bright/Muted, ColorBrewer Set2/Dark2/Paired, and Grayscale palettes with live swatch previews plus a native hex colour picker.
* **High-DPI Raster Exports, Presets & Reproducibility:** Added 150/300/600 DPI PNG and LZW-compressed TIFF downloads, *Nature*/*Science* column-width and 16:9/square size presets, standalone executable `.R` script export, JSON settings save/load, and an accessible one-click **Copy figure legend** button with progressive fallbacks for HTTP LAN hosts.

### 4. MCP Server & Container Improvements
* **Structured Summary Statistics in MCP:** Both stdio (`boxplotr_mcp_server.py`) and public HTTP (`deploy/boxplotr_mcp/app.py`) return structured JSON summary stats (`groups`, `omnibus`, `pairwise`, `figure_legend`) alongside the figure attachment, and expose `raincloud`, long-format data, colorblind palettes, notches, `varwidth`, Mean CI, `show_n`, paired/reference lines, significance testing, and figure sizing.
* **Lower Memory & Faster `ggplot2` Switching:** Moving package/module loading to startup in `server.R` cut steady-state container RAM by ~18 MiB (`249.2 MiB` vs `267.0 MiB` after 1 session; `254.2 MiB` vs `272.5 MiB` after 8 concurrent sessions) and sped up first `ggplot2` rendering by 2.6× (`812 ms` vs `2,160 ms`).
* **Docker Healthcheck & NAS Readiness:** Added a zero-worker-overhead Node healthcheck to `Dockerfile` and a UGREEN NAS Docker Compose manifest (`deploy/ugreen_nas/docker-compose.yml`).
