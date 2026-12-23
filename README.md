# BoxPlotR

The canonical repository is [jwildenhain/BoxPlotR.shiny](https://github.com/jwildenhain/BoxPlotR.shiny). The older [shiny-boxplot](https://github.com/jwildenhain/shiny-boxplot) repository is retained for historical reference. This repository contains the Shiny application, stdio plotting engine, public MCP gateway, Docker/NAS deployment configurations, IQ/OQ/PQ qualification suite, and illustrated guides.

See [v2.2.0 release notes](RELEASE_v2.2.0.md), [v2.2 IQ/OQ/PQ qualification record](docs/qualification-v2.2-2026-12-23.md), [UGREEN NAS Docker deployment](deploy/ugreen_nas/README.md), [MCP deployment instructions](deploy/boxplotr_mcp/README.md), and the [consolidation record](docs/consolidation-2026-09-18.md).

[![Version](https://img.shields.io/badge/BoxPlotR-v2.2.0-0ea5e9.svg)](RELEASE_v2.2.0.md)
[![R Version](https://img.shields.io/badge/R-v4.6.2-blue.svg)](https://www.r-project.org/)
[![Shiny Version](https://img.shields.io/badge/Shiny-v1.16.1-blue.svg)](https://shiny.posit.co/)
[![Docker Environment](https://img.shields.io/badge/Docker-rocker/shiny:latest-blue.svg)](https://hub.docker.com/r/rocker/shiny)
[![Model Context Protocol](https://img.shields.io/badge/MCP-Compliant-success.svg)](https://modelcontextprotocol.io)
[![Whiskers](https://img.shields.io/badge/Whiskers-Tukey%20%7C%20Spear%20%7C%20Altman-green.svg)](#advanced-statistical-capabilities)
[![Statistical Tests](https://img.shields.io/badge/Stats-Mann--Whitney%20%7C%20Welch%20%7C%20Kruskal%20%7C%20Friedman-purple.svg)](#advanced-statistical-capabilities)

This is the repository for the Shiny application presented in **"BoxPlotR: a web tool for generation of box plots"** (Spitzer et al., *Nature Methods* 2014).

![BoxPlotR Modernized Preview](assets/boxplotr_preview.png)

Advanced Statistical Capabilities
---------------------------------

BoxPlotR v2.2.0 is engineered for biostatistics, reproducible research, and rigorous exploratory data analysis, providing full feature parity across both **Modern (`ggplot2`)** and **Classic (Base R)** rendering engines:

### 1. Robust Whisker Calculations
* **Tukey Whiskers (`range = -1.5` in the custom BoxPlotR helper):** Whiskers extend to the most extreme data point within $1.5 \times \text{IQR}$ from the box hinges (verified identical to `grDevices::boxplot.stats()`). Outliers are plotted individually.
* **Spear Whiskers (`range = 0`):** Whiskers span the absolute minimum and maximum data values, treating no data points as outliers.
* **Altman Percentiles (`range > 0`):** Whiskers represent symmetric 5th and 95th percentiles directly from the sample distribution—ideal for larger clinical datasets ($n > 40$).

### 2. Precise Median Notches & Variable Box Widths
* **Notches:** Represent the approximate $95\%$ confidence interval around the median:
  $$\text{Median} \pm 1.58 \times \frac{\text{IQR}}{\sqrt{n}}$$
  Pre-transformed safely for logarithmic axes in `ggplot2`.
* **Sample-Size Weighted Box Widths (`varwidth`):** Scales box widths proportionally to $\sqrt{n}$ in both Classic R and Modern `ggplot2`.

### 3. Means, Confidence Intervals & Extended Summary Statistics
* Superimpose sample means as high-contrast red diamonds with customizable $83\%$, $90\%$, or $95\%$ $t$-based confidence intervals (verified to $10^{-12}$ against `stats::t.test()`).
* View and export an extended summary table covering quartiles, whiskers, $n$, Min, Max, IQR, SD, SEM, Outlier count, and Mean CI bounds (`Download statistics (.CSV)`).
* Hover over any plotted group to inspect exact group summaries, nearest observation value, row index, and outlier status.

### 4. Pairwise Multiple-Comparison Tests & Significance Brackets
* **Nonparametric:** Mann-Whitney U (unpaired) or Wilcoxon signed-rank (paired), paired with an omnibus **Kruskal-Wallis** (unpaired, $k \ge 3$) or **Friedman** (paired, $k \ge 3$) test.
* **Parametric:** Welch two-sample $t$-test (unpaired) or Paired $t$-test (paired), paired with an omnibus **Welch ANOVA** (unpaired, $k \ge 3$) or **Repeated-Measures ANOVA** (paired, $k \ge 3$).
* **Multiple-Testing Adjustment:** Benjamini-Hochberg (FDR), Holm, Bonferroni, or unadjusted (`none`), verified to $10^{-12}$ against `stats::pairwise.wilcox.test()` and `stats::pairwise.t.test()`.
* Render stacked significance brackets (`*` stars or exact adjusted $p$-values) directly onto linear or logarithmic plots, download the full results table as CSV, and auto-populate the publication figure legend.

### 5. Distribution Plot Families & Publication Overlays
* **Plot types:** Box plots, **Violin plots** (with optional nested mini-boxplot), **Bean plots**, and **Raincloud plots** (trimmed half-violin density + nested boxplot + jittered observations).
* **Overlays:** Centred, jittered, or beeswarm raw points with consistent transparency ($0\% =$ opaque, $99\% =$ transparent) and per-group colours; paired connecting lines across matched rows; custom labelled dashed reference/threshold lines; sample-size ($n=$) labels; and minimum-$n$ raw-point fallback.
* **Colorblind-Safe Palettes & Presets:** One-click **Okabe-Ito**, **Viridis**, **Paul Tol Bright/Muted**, **ColorBrewer Set2/Dark2/Paired**, and **Grayscale** palettes with live swatch previews, native hex colour picker, plus **Nature**, **Science**, **The Economist**, and **Financial Times** style guides.

### 6. Flexible Data Import & Reproducible Exports
* **Input formats:** Wide (one sample per column) or **tidy long format** (`Group + Value` + optional `Subgroup`), CSV/TSV/semicolon files, **multi-sheet Excel** (`.xls`/`.xlsx`) with worksheet selector, paste delimiter auto-detection, and UI group subsetting/reordering (`original`, `median`, `mean`, `alphabetical`, `custom`).
* **Export formats:** Vector **PDF** (Cairo), **SVG**, **EPS**; high-DPI raster **PNG** and **TIFF** (150/300/600 DPI with LZW compression) with **Nature/Science** single/double-column, 16:9 slide, and square size presets; Illustrator-ready **Transparent background** and **Unfilled shapes** modes; standalone runnable **R script (`.R`)** export; **JSON settings preset** save/load; CSV data/statistics/p-value exports; and one-click **Copy figure legend**.

---

Installation and Run Options
----------------------------

### 1) Run Natively via Docker (Recommended Isolated Deployment)

Deploy the fully-configured v2.2 Shiny container without installing R dependencies on your host:

```bash
# Build the Docker image (includes Node-based healthcheck for Docker / NAS monitoring)
docker build -t boxplotr:v2.2 .

# Run the container (maps the container server to host port 3838)
docker run -d --name boxplotr-shiny --restart unless-stopped -p 3838:3838 boxplotr:v2.2
```

Access the application in your web browser at `http://localhost:3838`. For UGREEN NAS / Docker Compose deployment, see [deploy/ugreen_nas/README.md](deploy/ugreen_nas/README.md).

### 2) Running the Automated Test & IQ / OQ / PQ Qualification Suites

Run the R `testthat` suite (including the 282-case log-scale & settings permutation matrix) inside the isolated container:

```bash
docker run --rm --workdir /srv/shiny-server --entrypoint Rscript \
  boxplotr:v2.2 -e "testthat::test_dir('tests', reporter='summary', stop_on_failure=TRUE)"
```

Run the full Installation (IQ), Operational (OQ), and Performance (PQ) qualification harness against a running container:

```bash
python3 tests/run_iq_oq_pq.py \
  --container boxplotr-shiny \
  --base-url http://127.0.0.1:3838/ \
  --concurrency 8 \
  --large-rows 5000 \
  --report-json /tmp/iq_oq_pq_results.json
```

---

### 3) Launch Natively from R and GitHub

1. Launch R / RStudio Console.
2. Install the necessary packages:
   ```R
   install.packages(c("shiny", "beeswarm", "vioplot", "beanplot", "RColorBrewer", "readxl", "sm", "testthat", "ggplot2", "jsonlite"))
   ```
3. Start the application directly:
   ```R
   shiny::runGitHub("BoxPlotR.shiny", "jwildenhain")
   ```

---

### 4) Install Natively on Shiny Server

To run BoxPlotR as a service on a dedicated Linux host (e.g. Ubuntu):

1. Install Shiny Server system dependencies:
   ```bash
   sudo apt-get update
   sudo apt-get install gdebi-core r-base
   ```
2. Download and install Posit Shiny Server from [posit.co/download/shiny-server/](https://posit.co/download/shiny-server/).
3. Pull the BoxPlotR repository into your Shiny Server apps directory (e.g., `/srv/shiny-server/`).
4. Install all required R packages system-wide:
   ```bash
   sudo R -e 'install.packages(c("shiny", "beeswarm", "vioplot", "beanplot", "RColorBrewer", "readxl", "sm", "testthat", "ggplot2", "jsonlite"), repos="https://cloud.r-project.org/")'
   ```
5. Restart the server service:
   ```bash
   sudo systemctl restart shiny-server
   ```

---

### 5) Public Model Context Protocol (MCP) Service

BoxPlotR is available to MCP-compatible AI assistants over public Streamable HTTP:

- Endpoint: `https://mcp.chemgrid.org/boxplotr/`
- Tool: `generate_boxplot`
- Authentication: none required
- Dataset limit: 5 MiB per request
- Usage limit: 20 plot generations per client IP per UTC day
- Capacity: 10 plot jobs can run concurrently
- Execution timeout: 120 seconds
- Output formats: PNG, SVG, and PDF (local stdio also supports TIFF)

#### Codex

```bash
codex mcp add boxplotr --url https://mcp.chemgrid.org/boxplotr/
```

Other clients, including Claude Desktop and Antigravity, can connect via remote Streamable HTTP MCP with no API key or custom authorization header.

#### Tool input (`generate_boxplot`)

`generate_boxplot` accepts wide or tidy long-format CSV/TSV data in `values`:

| Parameter | Values / purpose |
| --- | --- |
| `values` | CSV or TSV dataset (wide: one group per column; or tidy long format with `data_format="long"`) |
| `data_format`, `group_col`, `value_col` | `wide` (default) or `long` with grouping & numeric column names |
| `group_order` | `original`, `median_asc`, `median_desc`, `mean_asc`, `mean_desc`, `alpha_asc`, `alpha_desc` |
| `plot_type` | `boxplot`, `violin`, `beanplot`, or `raincloud` |
| `plot_engine` | `ggplot2` or `classic` |
| `style_guide` | `none`, `nature`, `science`, `economist`, `ft` |
| `whisker_type` | `tukey`, `spear`, or `altman` |
| `orientation`, `log_scale` | `vertical` or `horizontal`; optional `log10` axis |
| `title`, `subtitle`, `x_label`, `y_label` | Figure labels |
| `colors`, `color_palette` | Hexadecimal colours or built-in colorblind-safe palette (`okabe_ito`, `viridis`, `paul_tol_bright`, `paul_tol_muted`, `brewer_set2`, `brewer_dark2`, `brewer_paired`, `grayscale`) |
| `show_points`, `point_type` | Raw observations (`normal`, `jittered`, `beeswarm`) |
| `add_means`, `add_mean_ci`, `mean_ci_level` | Mean markers and 83% / 90% / 95% confidence interval error bars |
| `notch`, `varwidth`, `show_n`, `rotate_labels` | Median notches, $\sqrt{n}$ box widths, `n=` annotations, 45° label rotation |
| `violin_add_box`, `paired_lines`, `ref_lines` | Nested violin boxplot, paired row lines, dashed reference lines (`"0:Baseline, 50:Cutoff"`) |
| `show_significance`, `sig_test`, `sig_adjust`, `sig_label_type`, `sig_only_significant` | Pairwise significance tests (`wilcox` / `t_test`, `BH` / `holm` / `bonferroni` / `none`) and plot brackets (`stars` / `p_value`) |
| `width`, `height`, `dpi` | Figure dimensions in inches (3–16 in) and raster DPI (72–600) |
| `transparent_background`, `unfilled_shapes` | Remove page/panel backgrounds and shape area fills for Illustrator |
| `output_format` | `png`, `svg`, or `pdf` |

Example tool arguments:

```json
{
  "values": "Control,Treatment\n1.2,2.4\n1.5,2.9\n1.8,3.1\n1.4,2.8\n1.6,3.3",
  "plot_type": "raincloud",
  "plot_engine": "ggplot2",
  "style_guide": "nature",
  "color_palette": "okabe_ito",
  "title": "Treatment response",
  "show_n": true,
  "show_significance": true,
  "output_format": "png"
}
```

Each response contains a text summary—now including **structured JSON summary statistics** (`groups`, `omnibus`, `pairwise`, and a draft `figure_legend`)—plus one attachment: PNG uses MCP `image` content (`mimeType` and base64 `data`); SVG/PDF use MCP `resource` content (`resource.uri`, `resource.mimeType`, and base64 `resource.blob`).

#### Illustrated guide & privacy

The shareable guide at `https://boxplotr.chemgrid.org/mcp-guide.html` documents live examples. Datasets and raw client addresses are never sent to Google Analytics; client addresses are immediately converted to one-way pseudonymous identifiers for quota enforcement and privacy-safe operational analytics.

### 6) Local stdio Development Server

Run `boxplotr_mcp_server.py` locally over standard input/output (also supports `.tiff` output and `sig_paired` / `subgroup_col` options):

```bash
./boxplotr_mcp_server.py
```

Supply arguments using the nested `data_config`, `visualization`, `styling`, and `overlays` schema advertised by `tools/list`, with `output_path` ending in `.png`, `.svg`, `.pdf`, or `.tiff`.
