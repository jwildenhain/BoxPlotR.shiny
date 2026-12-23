shinyUI(fluidPage(
  style = "padding: 30px; max-width: 1400px; margin: 0 auto;",
  div(
    class = "header-bar",
    h1("BoxPlotR", span("free online box plot, violin plot, bean plot and raincloud plot generator", class = "subtitle")),
    span("v2.2 Modernized", class = "version-badge")
  ),
  tags$head(
    tags$script(src = "https://chemgrid.org/chemgrid-analytics.js?v=20260905-2"),
    tags$title("BoxPlotR — Free Online Box Plot, Violin Plot and Bean Plot Generator"),
    tags$meta(
      name = "description",
      content = paste(
        "Create publication-ready box plots, violin plots, bean plots and raincloud plots online",
        "from CSV, Excel or pasted data. Add raw points, means, confidence intervals and",
        "pairwise statistical tests, then export editable PDF, SVG, PNG or TIFF figures for free."
      )
    ),
    tags$meta(name = "robots", content = "index, follow, max-image-preview:large"),
    tags$link(rel = "canonical", href = "https://boxplotr.chemgrid.org/"),
    tags$meta(property = "og:type", content = "website"),
    tags$meta(property = "og:site_name", content = "BoxPlotR"),
    tags$meta(
      property = "og:title",
      content = "BoxPlotR — Free Online Scientific Plot Generator"
    ),
    tags$meta(
      property = "og:description",
      content = paste(
        "Create publication-ready box, violin, bean and raincloud plots from your data",
        "with pairwise p-value tests and export editable PDF, SVG, PNG or TIFF figures."
      )
    ),
    tags$meta(property = "og:url", content = "https://boxplotr.chemgrid.org/"),
    tags$meta(
      property = "og:image",
      content = "https://boxplotr.chemgrid.org/mcp-example-points-means.png"
    ),
    tags$meta(
      property = "og:image:alt",
      content = "Publication-ready BoxPlotR box plots with raw observations and means"
    ),
    tags$meta(name = "twitter:card", content = "summary_large_image"),
    tags$meta(
      name = "twitter:title",
      content = "BoxPlotR — Free Online Scientific Plot Generator"
    ),
    tags$meta(
      name = "twitter:description",
      content = "Create and export publication-ready box, violin, bean and raincloud plots online."
    ),
    tags$meta(
      name = "twitter:image",
      content = "https://boxplotr.chemgrid.org/mcp-example-points-means.png"
    ),
    tags$script(
      type = "application/ld+json",
      HTML(paste0(
        '{"@context":"https://schema.org","@type":"SoftwareApplication",',
        '"name":"BoxPlotR","url":"https://boxplotr.chemgrid.org/",',
        '"description":"Free online tool for creating publication-ready box plots, violin plots, bean plots and raincloud plots from CSV, Excel or pasted data.",',
        '"applicationCategory":"ScientificApplication","operatingSystem":"Web browser",',
        '"isAccessibleForFree":true,"offers":{"@type":"Offer","price":"0","priceCurrency":"USD"},',
        '"image":"https://boxplotr.chemgrid.org/mcp-example-points-means.png",',
        '"citation":"https://doi.org/10.1038/nmeth.2811",',
        '"sameAs":["https://github.com/jwildenhain/BoxPlotR.shiny","https://doi.org/10.1038/nmeth.2811"],',
        '"featureList":["Box plots","Violin plots","Bean plots","Raincloud plots","Pairwise significance tests","Colorblind-safe palettes","Raw data overlays","Editable PDF, SVG, PNG and TIFF exports","CSV and Excel input","Reproducible R script export"]}'
      ))
    ),
    tags$script(HTML(
      "
      (function () {
        const timers = new WeakMap();
        let lastMessage = '';

        function legacyCopy(text) {
          const previousFocus = document.activeElement;
          const field = Object.assign(document.createElement('textarea'), { value: text });
          field.setAttribute('readonly', '');
          field.style.cssText = 'position:fixed;inset-block-start:0;opacity:0';
          document.body.append(field);
          field.select();
          try {
            return document.execCommand('copy');
          } finally {
            field.remove();
            if (previousFocus && typeof previousFocus.focus === 'function') {
              previousFocus.focus({ preventScroll: true });
            }
          }
        }

        function report(button, ok) {
          const tip = button.nextElementSibling;
          clearTimeout(timers.get(button));
          button.removeAttribute('data-copied');
          button.removeAttribute('data-failed');
          let message = ok ? 'Copied to clipboard' : 'Copy failed';
          if (message === lastMessage) message += '\\u00A0';
          lastMessage = message;
          if (tip) tip.textContent = '';
          void button.offsetWidth;
          button.setAttribute(ok ? 'data-copied' : 'data-failed', '');
          requestAnimationFrame(function () {
            if (tip) tip.textContent = message;
          });
          timers.set(button, setTimeout(function () {
            button.removeAttribute('data-copied');
            button.removeAttribute('data-failed');
            if (tip) tip.textContent = '';
          }, 2200));
        }

        async function copyFromTarget(button, target) {
          const text = target.matches('input, textarea')
            ? target.value
            : (target.innerText || target.textContent || '').trim();
          if (!text) return;
          try {
            if (navigator.clipboard && typeof navigator.clipboard.writeText === 'function') {
              await navigator.clipboard.writeText(text);
            } else if (!legacyCopy(text)) {
              throw new Error('Copy failed');
            }
            report(button, true);
          } catch (e) {
            try {
              if (legacyCopy(text)) {
                report(button, true);
                return;
              }
            } catch (_) {}
            report(button, false);
          }
        }

        if ('CommandEvent' in window) {
          document.addEventListener('command', function (event) {
            if (event.command === '--copy' && event.source && event.target) {
              copyFromTarget(event.source, event.target);
            }
          }, true);
        } else {
          document.addEventListener('click', function (event) {
            if (event.defaultPrevented) return;
            const button = event.target.closest('button[command=\"--copy\"]');
            if (!button) return;
            const target = document.getElementById(button.getAttribute('commandfor'));
            if (target) copyFromTarget(button, target);
          });
        }
      })();
      "
    )),
    tags$style(HTML(
      "
      @import url('https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&display=swap');

      body, h1, h2, h3, h4, h5, h6, .shiny-text-output, label {
        font-family: 'Inter', sans-serif !important;
      }

      body {
        background: linear-gradient(135deg, #f0f7ff 0%, #f8fafc 100%);
        background-attachment: fixed;
        min-height: 100vh;
      }

      .header-bar {
        display: flex;
        align-items: center;
        justify-content: space-between;
        background: rgba(255, 255, 255, 0.7);
        backdrop-filter: blur(20px);
        -webkit-backdrop-filter: blur(20px);
        border: 1px solid rgba(255, 255, 255, 0.4);
        padding: 18px 28px;
        border-radius: 20px;
        margin-top: 10px;
        margin-bottom: 28px;
        box-shadow: 0 10px 30px rgba(0, 0, 0, 0.04);
      }

      .header-bar h1 {
        font-size: 26px;
        font-weight: 700;
        margin: 0;
        background: linear-gradient(135deg, #0f172a 0%, #0369a1 100%);
        -webkit-background-clip: text;
        -webkit-text-fill-color: transparent;
        display: flex;
        align-items: baseline;
        gap: 12px;
      }

      .header-bar .subtitle {
        font-size: 15px;
        font-weight: 400;
        color: #64748b;
        -webkit-text-fill-color: #64748b;
      }

      .version-badge {
        background: linear-gradient(135deg, #0ea5e9 0%, #0284c7 100%);
        color: white;
        font-size: 12px;
        font-weight: 600;
        padding: 4px 12px;
        border-radius: 99px;
        box-shadow: 0 4px 10px rgba(14, 165, 233, 0.2);
      }

      label.radio { display: inline-block; }
      .radio input[type=\"radio\"] { float: none; }

      .well {
        max-width: 350px;
        background: rgba(255, 255, 255, 0.72) !important;
        backdrop-filter: blur(16px) !important;
        -webkit-backdrop-filter: blur(16px) !important;
        border: 1px solid rgba(255, 255, 255, 0.5) !important;
        border-radius: 20px !important;
        box-shadow: 0 15px 35px rgba(15, 23, 42, 0.04) !important;
        padding: 24px !important;
      }
      .span4 { max-width: 350px; }

      input[type=\"text\"], input[type=\"number\"], select, textarea {
        background: rgba(255, 255, 255, 0.9) !important;
        border: 1px solid #cbd5e1 !important;
        border-radius: 10px !important;
        padding: 8px 12px !important;
        font-size: 14px !important;
        transition: all 0.2s ease-in-out !important;
        box-shadow: inset 0 2px 4px rgba(0, 0, 0, 0.02) !important;
        color: #1e293b !important;
      }
      input[type=\"text\"]:focus-visible, input[type=\"number\"]:focus-visible, select:focus-visible, textarea:focus-visible {
        border-color: #0ea5e9 !important;
        box-shadow: 0 0 0 4px rgba(14, 165, 233, 0.15), inset 0 2px 4px rgba(0, 0, 0, 0.02) !important;
        outline: 2px solid #0284c7 !important;
        outline-offset: 1px;
      }

      .selectize-control .selectize-input {
        background: rgba(255, 255, 255, 0.9) !important;
        border: 1px solid #cbd5e1 !important;
        border-radius: 10px !important;
        padding: 6px 12px !important;
        font-size: 14px !important;
        transition: all 0.2s ease-in-out !important;
        box-shadow: inset 0 2px 4px rgba(0, 0, 0, 0.02) !important;
        color: #1e293b !important;
        min-height: 34px !important;
        line-height: 20px !important;
        box-sizing: border-box !important;
      }
      .selectize-control .selectize-input > input[type='text'] {
        background: transparent !important;
        border: none !important;
        box-shadow: none !important;
        padding: 0 !important;
        margin: 0 !important;
        height: auto !important;
        min-height: 0 !important;
        line-height: inherit !important;
        box-sizing: border-box !important;
      }
      .selectize-control .selectize-input.focus {
        border-color: #0ea5e9 !important;
        box-shadow: 0 0 0 4px rgba(14, 165, 233, 0.15), inset 0 2px 4px rgba(0, 0, 0, 0.02) !important;
        outline: none !important;
        border-radius: 10px !important;
      }
      .selectize-dropdown {
        border-radius: 12px !important;
        border: 1px solid rgba(0, 0, 0, 0.05) !important;
        box-shadow: 0 10px 25px rgba(15, 23, 42, 0.08) !important;
        overflow: hidden !important;
        background: #ffffff !important;
        padding: 6px 0 !important;
      }
      .selectize-dropdown .selected {
        background: linear-gradient(135deg, #0ea5e9 0%, #0284c7 100%) !important;
        color: white !important;
        font-weight: 600 !important;
      }
      .selectize-dropdown .active {
        background: rgba(14, 165, 233, 0.08) !important;
        color: #0284c7 !important;
        font-weight: 500 !important;
      }

      label {
        font-weight: 600 !important;
        color: #334155 !important;
        font-size: 13.5px !important;
        margin-bottom: 6px !important;
      }

      .nav-tabs {
        border-bottom: 2px solid #e2e8f0 !important;
        margin-bottom: 24px !important;
        display: flex;
        flex-wrap: wrap;
        gap: 6px;
      }
      .nav-tabs > li {
        float: none !important;
        margin-bottom: -2px !important;
      }
      .nav-tabs > li > a {
        border: none !important;
        border-radius: 12px 12px 0 0 !important;
        padding: 10px 18px !important;
        color: #64748b !important;
        font-weight: 600 !important;
        background: transparent !important;
        transition: all 0.25s ease !important;
        font-size: 14.5px !important;
      }
      .nav-tabs > li > a:hover {
        color: #0f172a !important;
        background: rgba(14, 165, 233, 0.05) !important;
      }
      .nav-tabs > li.active > a,
      .nav-tabs > li.active > a:focus,
      .nav-tabs > li.active > a:hover {
        color: #ffffff !important;
        background: linear-gradient(135deg, #0ea5e9 0%, #0284c7 100%) !important;
        box-shadow: 0 8px 20px rgba(14, 165, 233, 0.2) !important;
      }

      .btn-default {
        background: linear-gradient(135deg, #0ea5e9 0%, #0284c7 100%) !important;
        color: #ffffff !important;
        border: none !important;
        border-radius: 12px !important;
        padding: 9px 16px !important;
        font-weight: 600 !important;
        font-size: 13px !important;
        box-shadow: 0 4px 14px rgba(14, 165, 233, 0.3) !important;
        transition: all 0.25s cubic-bezier(0.4, 0, 0.2, 1) !important;
        margin-bottom: 5px;
        min-block-size: 36px;
      }
      .btn-default:hover {
        background: linear-gradient(135deg, #0284c7 0%, #0369a1 100%) !important;
        color: #ffffff !important;
        transform: translateY(-1.5px) !important;
        box-shadow: 0 6px 20px rgba(14, 165, 233, 0.4) !important;
      }
      .btn-default:focus-visible, .copy-btn:focus-visible {
        outline: 3px solid #0369a1 !important;
        outline-offset: 2px !important;
      }
      .btn-secondary-soft {
        background: #f1f5f9 !important;
        color: #0f172a !important;
        border: 1px solid #cbd5e1 !important;
        box-shadow: none !important;
      }
      .btn-secondary-soft:hover {
        background: #e2e8f0 !important;
        color: #0f172a !important;
      }

      .plot-card {
        background: #ffffff !important;
        border-radius: 24px !important;
        padding: 28px !important;
        box-shadow: 0 20px 40px rgba(15, 23, 42, 0.05) !important;
        margin-top: 15px;
        margin-bottom: 20px;
        border: 1px solid rgba(226, 232, 240, 0.8) !important;
      }

      #boxPlot {
        max-width: 100%;
        overflow: hidden;
      }
      #boxPlot img {
        display: block;
        height: auto !important;
        margin: 0 auto;
        max-width: 100% !important;
      }

      .hover-inspector {
        display: flex;
        flex-wrap: wrap;
        align-items: center;
        gap: 8px;
        margin-top: 14px;
        padding: 10px 14px;
        border-radius: 12px;
        font-size: 13px;
        background: #f8fafc;
        border: 1px solid #e2e8f0;
        color: #334155;
      }
      .hover-inspector.muted { color: #64748b; font-style: italic; }
      .hover-inspector.active { background: #f0f9ff; border-color: #bae6fd; }
      .hover-chip {
        display: inline-block;
        padding: 2px 8px;
        border-radius: 99px;
        background: #ffffff;
        border: 1px solid #cbd5e1;
        font-size: 12px;
        font-weight: 500;
      }
      .hover-chip.outlier {
        background: #fef2f2;
        border-color: #fca5a5;
        color: #b91c1c;
        font-weight: 700;
      }

      .palette-swatches {
        display: flex;
        gap: 6px;
        margin: 6px 0 12px;
        align-items: center;
      }
      .palette-swatch {
        width: 24px;
        height: 24px;
        border-radius: 6px;
        border: 1px solid rgba(15, 23, 42, 0.2);
        display: inline-block;
      }
      .color-picker-row {
        display: flex;
        align-items: center;
        gap: 8px;
        margin: 6px 0 10px;
      }
      .color-picker-row input[type=\"color\"] {
        width: 38px;
        height: 36px;
        padding: 2px;
        border: 1px solid #cbd5e1;
        border-radius: 8px;
        background: #fff;
        cursor: pointer;
      }

      .table-card {
        background: #ffffff !important;
        border-radius: 20px !important;
        padding: 24px !important;
        box-shadow: 0 10px 30px rgba(15, 23, 42, 0.03) !important;
        border: 1px solid rgba(226, 232, 240, 0.8) !important;
        overflow-x: auto;
        -webkit-overflow-scrolling: touch;
      }
      .card-header-row {
        display: flex;
        flex-wrap: wrap;
        align-items: center;
        justify-content: space-between;
        gap: 10px;
        margin-bottom: 10px;
      }
      .omnibus-summary {
        background: #f0f9ff;
        border-left: 4px solid #0284c7;
        padding: 8px 12px;
        border-radius: 8px;
        margin-bottom: 10px;
      }

      .table-card table {
        width: 100%;
        border-collapse: separate;
        border-spacing: 0;
        margin-top: 8px;
      }
      .table-card th {
        background: #f8fafc;
        color: #475569;
        font-weight: 700;
        text-transform: uppercase;
        font-size: 11px;
        letter-spacing: 0.05em;
        padding: 10px 14px;
        border-bottom: 2px solid #e2e8f0;
      }
      .table-card td {
        padding: 10px 14px;
        border-bottom: 1px solid #f1f5f9;
        color: #334155;
        font-size: 13px;
      }
      .table-card tr:last-child td { border-bottom: none; }

      .controls-row {
        display: flex;
        gap: 8px;
        margin-top: 12px;
        flex-wrap: wrap;
        align-items: center;
      }
      .export-options {
        background: rgba(255, 255, 255, 0.78);
        border: 1px solid #e2e8f0;
        border-radius: 16px;
        padding: 14px 18px;
      }
      .export-options-grid {
        display: flex;
        flex-wrap: wrap;
        gap: 14px;
        align-items: center;
      }

      /* Copy legend button & live region (Modern Web Guidance) */
      .copy-wrap {
        display: inline-flex;
        align-items: center;
        gap: 10px;
        margin-top: 8px;
      }
      .copy-btn {
        min-inline-size: 24px;
        min-block-size: 36px;
        padding: 8px 14px;
        border-radius: 10px;
        border: 1px solid #0284c7;
        background: #0284c7;
        color: #ffffff;
        font-weight: 600;
        font-size: 13px;
        cursor: pointer;
        transition: background 0.15s ease;
      }
      .copy-btn:hover { background: #0369a1; }
      .copy-btn[data-copied] { background: #15803d; border-color: #15803d; }
      .copy-btn[data-failed] { background: #b91c1c; border-color: #b91c1c; }
      .copy-tip {
        font-size: 13px;
        font-weight: 600;
        color: #15803d;
        opacity: 0;
        transition: opacity 0.2s ease;
      }
      .copy-btn[data-copied] + .copy-tip,
      .copy-btn[data-failed] + .copy-tip { opacity: 1; }
      .copy-btn[data-failed] + .copy-tip { color: #b91c1c; }
      @media (prefers-reduced-motion: reduce) {
        .copy-btn, .copy-tip, .btn-default { transition: none !important; transform: none !important; }
      }

      .sidebar-divider {
        border: 0;
        border-top: 1px solid #e2e8f0;
        margin: 14px 0;
      }

      h4 {
        font-size: 18px !important;
        font-weight: 700 !important;
        color: #0f172a !important;
        margin-top: 0 !important;
        margin-bottom: 14px !important;
      }
      h5 {
        font-size: 15px !important;
        font-weight: 600 !important;
        color: #1e293b !important;
        margin-top: 16px !important;
        margin-bottom: 8px !important;
      }
      p {
        color: #475569 !important;
        line-height: 1.6 !important;
        font-size: 14px !important;
      }

      .irs-bar {
        background: linear-gradient(90deg, #0ea5e9 0%, #0284c7 100%) !important;
        border-top: 1px solid #0284c7 !important;
        border-bottom: 1px solid #0284c7 !important;
        height: 8px !important;
      }
      .irs-single {
        background: #0284c7 !important;
        font-weight: 600 !important;
        border-radius: 6px !important;
      }
      .irs-slider {
        background: #f8fafc !important;
        border: 2px solid #0284c7 !important;
        box-shadow: 0 4px 8px rgba(0,0,0,0.1) !important;
        width: 18px !important;
        height: 18px !important;
        border-radius: 99px !important;
      }
      .irs-line {
        height: 8px !important;
        border-radius: 4px !important;
      }

      .seo-intro {
        background: rgba(255, 255, 255, 0.78);
        border: 1px solid rgba(148, 163, 184, 0.25);
        border-radius: 16px;
        box-shadow: 0 10px 28px rgba(15, 23, 42, 0.04);
        color: #334155;
        line-height: 1.65;
        margin: -10px 0 24px;
        padding: 18px 24px;
      }
      .seo-intro p { margin: 0 0 10px; }
      .seo-intro nav { display: flex; flex-wrap: wrap; gap: 8px 18px; }
      .seo-intro a { color: #0369a1; font-weight: 600; }

      @media (max-width: 600px) {
        .container-fluid { padding: 16px !important; }
        .header-bar {
          align-items: flex-start;
          flex-direction: column;
          gap: 12px;
          margin-bottom: 20px;
          padding: 18px 20px;
        }
        .header-bar h1 { display: block; font-size: 24px; line-height: 1.2; width: 100%; }
        .header-bar .subtitle { display: block; font-size: 13px; line-height: 1.4; margin-top: 6px; }
        .version-badge { align-self: flex-start; }
        .seo-intro { line-height: 1.5; margin: -4px 0 18px; padding: 15px 17px; }
        .seo-intro p { font-size: 13.5px !important; }
        .seo-intro nav { gap: 4px 14px; }
        .seo-intro a { padding: 3px 0; }
        .well, .span4 { max-width: none; padding: 20px !important; }
        .nav-tabs { gap: 4px; }
        .nav-tabs > li > a { border-radius: 10px !important; font-size: 13px !important; padding: 9px 12px !important; }
        .plot-card, .table-card { border-radius: 16px !important; padding: 16px !important; }
      }
      "
    ))
  ),
  div(
    class = "seo-intro",
    p(
      strong("Create publication-ready statistical figures without coding. "),
      "Upload CSV or Excel data (wide or tidy long format), or paste a numeric table, then customise box plots, ",
      "violin plots, bean plots and raincloud plots with raw observations, means, confidence intervals, ",
      "pairwise significance tests, colorblind-safe palettes, journal styles and editable PDF, SVG, PNG or TIFF export. BoxPlotR is free and open source."
    ),
    tags$nav(
      `aria-label` = "BoxPlotR guides",
      tags$a(href = "box-plot-generator.html", "Box plot generator guide"),
      tags$a(href = "violin-plot-generator.html", "Violin plot guide"),
      tags$a(href = "publication-ready-plots.html", "Publication-ready figures"),
      tags$a(href = "box-plot-whiskers.html", "Whisker definitions")
    )
  ),
  sidebarLayout(
    sidebarPanel(
      conditionalPanel(
        condition = "input.tabs1=='About' || input.tabs1=='Figure legend template' || input.tabs1=='News' || input.tabs1=='MCP API' || input.tabs1=='FAQ'",
        h4("BoxPlotR v2.2"),
        p("Switch to Data upload to import CSV, TSV, Excel, or pasted tables, or open Data visualization to customise plots, statistics, and exports.")
      ),
      conditionalPanel(
        condition = "input.tabs1=='Data upload'",
        h4("Enter data"),
        radioButtons(
          "dataInput", "",
          list("Load sample data" = 1, "Upload file" = 2, "Paste data" = 3)
        ),
        conditionalPanel(
          condition = "input.dataInput=='1'",
          h5("Load sample data:"),
          radioButtons(
            "sampleData", "Load sample data",
            list(
              "Example 1 (100,76,16,76,41 data points)" = 1,
              "Example 2 (3 columns with 100 data points)" = 2,
              "Example 3 (Log scale, Excel format)" = 3,
              "Example 4 (Tidy long format, 4 conditions)" = 4
            )
          )
        ),
        conditionalPanel(
          condition = "input.dataInput=='2'",
          h5("Upload data file:"),
          fileInput(
            "upload", "", multiple = FALSE,
            accept = c(
              "text/csv", "text/comma-separated-values",
              "text/tab-separated-values", "text/plain",
              ".csv", ".tsv", ".xls", ".xlsx"
            )
          ),
          conditionalPanel(
            condition = "output.isExcelUpload",
            selectInput("excelSheet", "Excel worksheet:", choices = NULL)
          ),
          radioButtons(
            "fileSepDF", "Delimiter (ignored for Excel files):",
            list("Comma" = 1, "Tab" = 2, "Semicolon" = 3, "Auto-detect" = "auto")
          ),
          HTML(paste(
            "<p>Supports .csv, .tab, .txt, .xls, and .xlsx. ",
            "Data in <a href=\"https://en.wikipedia.org/wiki/",
            "Delimiter-separated_values\">delimited text files</a> can be ",
            "separated by comma, tab or semicolon. Multi-sheet Excel workbooks ",
            "let you choose any worksheet.</p>",
            sep = ""
          ))
        ),
        conditionalPanel(
          condition = "input.dataInput=='3'",
          h5("Paste data below:"),
          tags$textarea(id = "myData", rows = 10, cols = 5, ""),
          actionButton("clearText_button", "Clear data"),
          radioButtons(
            "fileSepP", "Separator:",
            list("Auto-detect (Excel / CSV)" = "auto", "Comma" = 1, "Tab" = 2, "Semicolon" = 3),
            selected = "auto"
          )
        ),
        tags$hr(class = "sidebar-divider"),
        h5("Table layout"),
        radioButtons(
          "dataFormat", "Data format:",
          list("Wide (one group per column)" = "wide", "Long / tidy (Group + Value columns)" = "long"),
          selected = "wide"
        ),
        conditionalPanel(
          condition = "input.dataFormat=='long'",
          selectInput("longGroupCol", "Group column:", choices = NULL),
          selectInput("longValueCol", "Numeric value column:", choices = NULL),
          selectInput("longSubgroupCol", "Optional subgroup column:", choices = c("None" = "none"))
        ),
        tags$hr(class = "sidebar-divider"),
        h5("Group selection & ordering"),
        selectizeInput("selectedGroups", "Include / custom-order groups:", choices = NULL, multiple = TRUE),
        selectInput(
          "groupOrder", "Sort groups by:",
          list(
            "Original order" = "original",
            "Median (ascending)" = "median_asc",
            "Median (descending)" = "median_desc",
            "Mean (ascending)" = "mean_asc",
            "Mean (descending)" = "mean_desc",
            "Alphabetical (A-Z)" = "alpha_asc",
            "Alphabetical (Z-A)" = "alpha_desc",
            "Custom (selection order)" = "custom"
          ),
          selected = "original"
        )
      ),
      conditionalPanel(
        condition = "input.tabs1=='Data visualization'",
        radioButtons("plotType", "", list("Boxplot" = 0, "Other (Violin / Bean / Raincloud)" = 1)),
        conditionalPanel(
          condition = "input.plotType=='1'",
          radioButtons(
            "otherPlotType", "",
            list("Violin plot" = 0, "Bean plot" = 1, "Raincloud plot" = 2)
          ),
          HTML(paste(
            "<p style=\"color:#64748b\">Violin plots use <a href=\"https://cran.r-project.org/web/packages/vioplot/",
            "index.html\">vioplot</a> / ggplot2; bean plots use <a href=\"https://cran.r-project.org/web/packages/",
            "beanplot/index.html\">beanplot</a> / ggplot2; raincloud plots combine half-violin density, box plot and raw points.</p>",
            sep = ""
          )),
          textInput("myOtherPlotColours", "Colour(s):", value = "light grey, white"),
          conditionalPanel(
            condition = "input.otherPlotType=='0'",
            checkboxInput("violinAddBox", "Add nested box plot inside violin", FALSE),
            helpText("Colour of the 'violin area'")
          ),
          conditionalPanel(
            condition = "input.otherPlotType=='2'",
            helpText("Raincloud combines half-violin density, nested boxplot, and raw observations.")
          ),
          conditionalPanel(
            condition = "input.otherPlotType=='0' || input.otherPlotType=='2'",
            textInput("violinBorder", "Border / outline colour:", value = "grey")
          ),
          conditionalPanel(
            condition = "input.otherPlotType=='1'",
            helpText("Up to 4 colours: area of beans, lines inside, lines outside, and average line."),
            textInput("beanBorder", "Border colour:", value = "grey"),
            radioButtons("beanPlotMedianMean", "Display:", list("Median" = 0, "Mean" = 1))
          )
        ),
        selectInput(
          "styleGuide", "Preset Style Guide:",
          list(
            "Custom / None" = "none",
            "Nature Journal" = "nature",
            "Science Journal" = "science",
            "The Economist" = "economist",
            "Financial Times" = "ft"
          ),
          selected = "none"
        ),
        selectInput(
          "colorPalette", "Colorblind-Safe Palette:",
          list(
            "Custom (manual colour list)" = "custom",
            "Okabe-Ito (Colorblind-safe)" = "okabe_ito",
            "Viridis (Perceptually uniform)" = "viridis",
            "Paul Tol Bright (Colorblind-safe)" = "paul_tol_bright",
            "Paul Tol Muted (Colorblind-safe)" = "paul_tol_muted",
            "ColorBrewer Set2" = "brewer_set2",
            "ColorBrewer Dark2" = "brewer_dark2",
            "ColorBrewer Paired" = "brewer_paired",
            "Grayscale (Print-safe)" = "grayscale"
          ),
          selected = "custom"
        ),
        uiOutput("paletteSwatches"),
        div(
          class = "color-picker-row",
          tags$label(`for` = "quickColorPicker", "Pick colour:", style = "margin:0;"),
          tags$input(id = "quickColorPicker", type = "color", value = "#0284c7",
                     onchange = "Shiny.setInputValue('quickColorPicker', this.value)"),
          actionButton("addPickedColor", "Append HEX", class = "btn-secondary-soft")
        ),
        radioButtons(
          "plotEngine", "Plot rendering engine:",
          list("Classic (Base R)" = "classic", "Modern (ggplot2)" = "ggplot")
        ),
        tags$hr(class = "sidebar-divider"),
        h4("Plot options"),
        checkboxInput("plotDataPoints", "Minimum number of data points", FALSE),
        conditionalPanel(
          condition = "input.plotDataPoints",
          numericInput("nrOfDataPoints", "Data point limit:", value = 5, min = 5)
        ),
        checkboxInput("showDataPoints", "Add data points", FALSE),
        conditionalPanel(
          condition = "input.showDataPoints",
          radioButtons("datapointType", "", list("Default" = 0, "Bee swarm" = 1, "Jittered" = 2)),
          sliderInput("pointTransparency", "Transparency of data points (%)", min = 0, max = 99, value = 50),
          sliderInput("pointSize", "Size of data points", min = 1, max = 20, value = 10),
          HTML("<p style=\"color:#64748b\">Using <a href=\"https://cran.r-project.org/package=beeswarm\">beeswarm</a> / ggplot2 jitter.</p>"),
          textInput("pointColors", "Point colour(s):", value = "black")
        ),
        checkboxInput("pairedLines", "Connect paired observations (by row)", FALSE),
        checkboxInput("showNrOfPoints", "Display number of data points", FALSE),
        textInput("refLines", "Reference line(s) (e.g., 0:Baseline, 50:Cutoff):", value = ""),
        tags$hr(class = "sidebar-divider"),
        checkboxInput("showSig", "Pairwise significance tests & p-value brackets", FALSE),
        conditionalPanel(
          condition = "input.showSig",
          selectInput(
            "sigTest", "Statistical test:",
            list(
              "Mann-Whitney U / Kruskal-Wallis" = "wilcox",
              "Welch t-test / Welch ANOVA" = "t_test"
            ),
            selected = "wilcox"
          ),
          selectInput(
            "sigAdjust", "Multiple testing correction:",
            list(
              "Benjamini-Hochberg (FDR)" = "BH",
              "Holm" = "holm",
              "Bonferroni" = "bonferroni",
              "None (unadjusted)" = "none"
            ),
            selected = "BH"
          ),
          radioButtons(
            "sigLabelType", "Bracket labels:",
            list("Significance stars (*)" = "stars", "Exact adjusted p-values" = "p_value"),
            selected = "stars"
          ),
          checkboxInput("sigOnlySignificant", "Show only significant brackets (p < 0.05)", TRUE),
          checkboxInput("sigPaired", "Paired test (matched rows)", FALSE)
        ),
        conditionalPanel(
          condition = "input.plotType=='0'",
          tags$hr(class = "sidebar-divider"),
          checkboxInput("whiskerDefinition", "Definition of whisker extent", FALSE),
          conditionalPanel(
            condition = "input.whiskerDefinition",
            radioButtons("whiskerType", "", list("Tukey" = 0, "Spear" = 1, "Altman" = 2)),
            HTML(paste(
              "<p style=\"color:#64748b\">Tukey - whiskers extend to data points within 1.5 x ",
              "<a href=\"https://en.wikipedia.org/wiki/Interquartile_range\">IQR</a> of 1st/3rd ",
              "<a href=\"https://en.wikipedia.org/wiki/Quartile\">quartile</a>; ",
              "Spear - whiskers extend to minimum and maximum values; ",
              "Altman - whiskers extend to 5th and 95th percentile (use only if n&gt;40)</p>",
              sep = ""
            ))
          ),
          checkboxInput("addMeans", "Add sample means", FALSE),
          conditionalPanel(
            condition = "input.addMeans",
            checkboxInput("addMeanCI", "Add confidence intervals of means", FALSE),
            conditionalPanel(
              condition = "input.addMeanCI",
              radioButtons("meanCI", "Define confidence interval of means:", list("83%" = 83, "90%" = 90, "95%" = 95))
            )
          ),
          checkboxInput("myVarwidth", "Variable width boxes", FALSE),
          helpText("Widths of boxes are proportional to square-roots of the number of observations."),
          checkboxInput("myNotch", "Add notches", FALSE),
          HTML(paste(
            "<p style=\"color:#64748b\">+/-1.58*<a href=\"https://en.wikipedia.org/wiki/Interquartile_range\">IQR</a>/sqrt(n) - ",
            "gives roughly 95% confidence that two medians differ (Chambers et al., 1983)</p>",
            sep = ""
          )),
          conditionalPanel(
            condition = "input.myNotch",
            HTML(paste(
              "<p>The notches are defined as +/-1.58*<a href=\"https://en.wikipedia.org/wiki/Interquartile_range\">IQR</a>/sqrt(n) ",
              "and represent the 95% <a href=\"https://en.wikipedia.org/wiki/Confidence_interval\">confidence interval</a> for each median. ",
              "Non-overlapping notches give roughly 95% confidence that two medians differ (Chambers et al., 1983).</p>",
              sep = ""
            ))
          ),
          textInput("myColours", "Colour(s):", value = "light grey, white"),
          helpText("Colours in HEX format can be chosen on https://colorbrewer2.org/")
        ),
        tags$hr(class = "sidebar-divider"),
        checkboxInput("labelsTitle", "Modify labels and title", FALSE),
        conditionalPanel(
          condition = "input.labelsTitle",
          checkboxInput("xaxisLabelAngle", "Rotate sample names", FALSE),
          textInput("myXlab", "X-axis label:", value = ""),
          textInput("myYlab", "Y-axis label:", value = ""),
          textInput("myTitle", "Boxplot title:", value = ""),
          textInput("mySubtitle", "Boxplot subtitle:", value = "")
        ),
        checkboxInput("plotSize", "Adjust plot size & journal presets", FALSE),
        conditionalPanel(
          condition = "input.plotSize",
          selectInput(
            "sizePreset", "Journal / figure size preset:",
            list(
              "Custom (manual px)" = "custom",
              "Nature single column (89 x 75 mm)" = "nature_single",
              "Nature double column (183 x 115 mm)" = "nature_double",
              "Science single column (90 x 75 mm)" = "science_single",
              "Science double column (180 x 115 mm)" = "science_double",
              "Presentation 16:9 (960 x 540 px)" = "slide_16_9",
              "Square figure (650 x 650 px)" = "square"
            ),
            selected = "custom"
          ),
          numericInput("myHeight", "Plot height (px):", value = 550),
          numericInput("myWidth", "Plot width (px):", value = 750),
          selectInput(
            "exportDpi", "Raster export resolution (PNG / TIFF):",
            list("300 DPI (Publication)" = 300, "600 DPI (High-res print)" = 600, "150 DPI (Web / Slides)" = 150),
            selected = 300
          )
        ),
        checkboxInput("fontSizes", "Change font sizes", FALSE),
        conditionalPanel(
          condition = "input.fontSizes",
          numericInput("cexTitle", "Title font size:", value = 14),
          numericInput("cexAxislabel", "Axis label size:", value = 14),
          numericInput("cexAxis", "Axis font size:", value = 12)
        ),
        h5("Orientation of box plots:"),
        radioButtons("myOrientation", "", list("Vertical" = 0, "Horizontal" = 1)),
        conditionalPanel(
          condition = "input.myOrientation=='0'",
          textInput("ylimit", "Y-axis range (e.g., 0,10):", value = "")
        ),
        conditionalPanel(
          condition = "input.myOrientation=='1'",
          textInput("xlimit", "X-axis range (e.g., 0,10):", value = "")
        ),
        checkboxInput("logScale", "Change to log scale (only for data >0)", FALSE),
        h5("Add grid:"),
        radioButtons("addGrid", "", list("None" = 0, "X & Y" = 1, "X only" = 2, "Y only" = 3)),
        tags$hr(class = "sidebar-divider"),
        h5("Save / restore settings"),
        downloadButton("downloadPresetJSON", "Save settings (.JSON)"),
        fileInput("uploadPresetJSON", "Load settings (.JSON):", accept = c(".json", "application/json"))
      )
    ),
    mainPanel(
      tabsetPanel(
        tabPanel(
          "About",
          HTML(paste(
            "<br><p>This application was developed with Nature Methods and ",
            "you can find the publication <a href=\"http://www.nature.com/",
            "nmeth/journal/v11/n2/full/nmeth.2811.html\">here</a>. ",
            "BoxPlotR has also been mentioned in this <a href=\"http://",
            "www.nature.com/nmeth/journal/v11/n2/full/nmeth.2837.html\">",
            "editorial</a> and this <a href=\"http://blogs.nature.com/",
            "methagora/2014/01/bring-on-the-box-plots-boxplotr.html\">",
            "blog entry</a>. Nature Methods also dedicated a <a href=\"",
            "http://www.nature.com/nmeth/journal/v11/n2/full/nmeth.2807.html\"",
            ">Points of View</a> and a <a href=\"http://www.nature.com/nmeth/",
            "journal/v11/n2/full/nmeth.2813.html\">Points of Significance",
            "</a> column to box plots. We hope that you find <a href=\"http://",
            "www.nature.com/nmeth/journal/v11/n2/full/nmeth.2811.html\">BoxPlotR</a> ",
            "useful and we welcome suggestions for additional features.</p>",
            sep = ""
          )),
          h5("Support BoxPlotR"),
          HTML(paste(
            "<p>Please consider supporting the development and maintenance ",
            "of BoxPlotR with a <a href=\"https://www.paypal.com/pools/c/",
            "9oezkBOeV3\" target=\"_blank\" rel=\"noopener noreferrer\">donation</a>.</p>",
            sep = ""
          )),
          h5("Software references"),
          HTML(paste(
            "<p>R Core Team. <i><a href=\"https://www.r-project.org/\">R</a>: A Language and Environment for Statistical ",
            "Computing.</i> R Foundation for Statistical Computing, Vienna (2026) <br>",
            "Chang, W., Cheng, J., Allaire, J., Sievert, C., Schloerke, B., Xie, Y., Allen, J., McPherson, J., Dipert, A., &amp; Borges, B. ",
            "<i><a href=\"https://shiny.posit.co/\">shiny</a>: Web Application Framework for R.</i> (2026) <br>",
            "Wickham, H. <i><a href=\"https://ggplot2.tidyverse.org/\">ggplot2</a>: Elegant Graphics for Data Analysis.</i> Springer-Verlag New York (2016) <br>",
            "Wickham, H. &amp; Bryan, J. <i><a href=\"https://readxl.tidyverse.org/\">readxl</a>: Read Excel Files.</i> <br>",
            "Adler, D. &amp; Kelly, S. T. <i><a href=\"https://cran.r-project.org/web/packages/vioplot/index.html\">vioplot</a>: Violin plot.</i> <br>",
            "Eklund, A. <i><a href=\"https://cran.r-project.org/web/packages/beeswarm/index.html\">beeswarm</a>: The bee swarm plot, an alternative to stripchart.</i> <br>",
            "Kampstra, P. <i><a href=\"https://cran.r-project.org/web/packages/beanplot/index.html\">Beanplot</a>: A Boxplot Alternative for Visual Comparison of Distributions.</i> Journal of Statistical Software 28(1), 1-9 (2008) <br>",
            "Neuwirth, E. <i><a href=\"https://cran.r-project.org/web/packages/RColorBrewer/index.html\">RColorBrewer</a>: ColorBrewer palettes.</i></p>",
            sep = ""
          )),
          h6(paste(
            "This application was created by the Tyers and Rappsilber labs. ",
            "Please send bugs and feature requests to Michaela Spitzer ",
            "(michaela.spitzer(at)gmail.com) and Jan Wildenhain ",
            "(jan.wildenhain(at)gmail.com). This application uses the shiny ",
            "package from Posit / RStudio.",
            sep = ""
          ))
        ),
        tabPanel(
          "Data upload",
          tableOutput("filetable"),
          h6("This application was created by the Tyers and Rappsilber labs.")
        ),
        tabPanel(
          "Data visualization",
          div(
            class = "export-options",
            h5("Export options (PDF, SVG, PNG, TIFF & reproducible R script)", style = "margin-top:0 !important;"),
            div(
              class = "export-options-grid",
              checkboxInput("transparentBackground", "Transparent background", FALSE),
              checkboxInput("unfilledShapes", "Unfilled shapes", FALSE)
            ),
            helpText("Remove background and shape fills for recolouring in Illustrator (applies to PDF, SVG, and PNG downloads; outlines, whiskers and labels stay visible).")
          ),
          div(
            class = "controls-row",
            downloadButton("downloadPlotEPS", "Download eps-file"),
            downloadButton("downloadPlotPDF", "Download pdf-file"),
            downloadButton("downloadPlotSVG", "Download svg-file"),
            downloadButton("downloadPlotPNG", "Download png-file"),
            downloadButton("downloadPlotTIFF", "Download tiff-file"),
            downloadButton("downloadRScript", "Download R script (.R)", class = "btn-secondary-soft")
          ),
          div(
            class = "plot-card",
            plotOutput(
              "boxPlot", height = "100%", width = "100%",
              hover = hoverOpts(id = "plot_hover", delay = 120, delayType = "throttle")
            ),
            uiOutput("hoverInfoCard")
          ),
          div(
            class = "table-card",
            div(
              class = "card-header-row",
              h4("Box plot statistics"),
              div(
                style = "display:flex; gap:12px; align-items:center; flex-wrap:wrap;",
                checkboxInput("expandedStats", "Extended stats (SD, SEM, IQR, Min/Max, Outliers)", TRUE),
                downloadButton("downloadStatsCSV", "Download statistics (.CSV)")
              )
            ),
            tableOutput("boxplotStatsTable")
          ),
          uiOutput("pairwiseStatsCard"),
          br(),
          h6("This application was created by the Tyers and Rappsilber labs.")
        ),
        tabPanel(
          "Figure legend template",
          h5("Box plot description for figure legend:"),
          textOutput("FigureLegend"),
          tags$span(
            class = "copy-wrap",
            tags$button(
              type = "button",
              class = "copy-btn",
              command = "--copy",
              commandfor = "FigureLegend",
              "Copy figure legend"
            ),
            tags$span(class = "copy-tip", role = "status")
          ),
          h5("Further information to be added to the figure legend:"),
          p("Describe what the groups represent, measurement units, and explain colours or reference lines if used."),
          downloadButton("downloadBoxplotData", "Download box plot data as .CSV file"),
          h6("This application was created by the Tyers and Rappsilber labs.")
        ),
        tabPanel(
          "News",
          h5("December 23, 2026 — BoxPlotR v2.2"),
          HTML(paste(
            "<p><b>Major feature and parity release:</b> Added pairwise statistical significance testing ",
            "(Mann-Whitney U / Kruskal-Wallis and Welch t-test / Welch ANOVA with BH, Holm or Bonferroni correction) ",
            "with plot brackets and CSV export; raincloud plots and violin + nested boxplot hybrids; paired connecting lines; ",
            "custom reference/threshold lines; tidy long-format input and multi-sheet Excel support; paste delimiter auto-detection; ",
            "group subsetting and sorting; one-click colorblind-safe palettes (Okabe-Ito, Viridis, Paul Tol, ColorBrewer) plus visual colour picker; ",
            "high-DPI PNG/TIFF export with Nature/Science journal size presets; standalone reproducible R script export; JSON preset save/load; ",
            "interactive hover/outlier inspection; one-click figure legend copy; full Classic/ggplot2 feature parity fixes; and enriched MCP summary statistics.</p>",
            sep = ""
          )),
          h5("October 5, 2026"),
          HTML(paste(
            "<p><b>Minor bugfix update:</b> Restored transparent figure downloads. PDF and SVG exports now offer transparent backgrounds and unfilled shapes for recolouring in Illustrator, ",
            "while keeping outlines, whiskers and labels editable. Both options are also available through MCP for PNG, SVG and PDF. ",
            "Fixed PDF font rendering in the modern plotting engine and corrected MCP usage analytics.</p>",
            sep = ""
          )),
          h5("September 13, 2026"),
          HTML(paste(
            "<p><b>Public BoxPlotR MCP launch:</b> AI assistants can now connect directly to <code>https://mcp.chemgrid.org/boxplotr/</code> without an account or API key. ",
            "A new <a href=\"mcp-guide.html\" target=\"_blank\">illustrated MCP guide</a> shows custom colours, ",
            "raw-point and mean overlays, violin geometry, logarithmic axes, journal styles and editorial examples.</p>",
            sep = ""
          )),
          h5("August 11, 2026"),
          HTML(paste(
            "<p><b>MCP output delivery update:</b> The BoxPlotR MCP server now returns generated plot files directly in the JSON-RPC tool response, ",
            "while still saving the file to <code>output_path</code>.</p>",
            sep = ""
          )),
          h5("May 30, 2026"),
          HTML(paste(
            "<p>Introduced support for the <b>Modern (ggplot2)</b> rendering engine with real-time customized fill colors, ",
            "alpha levels, jittered raw data point overlays, red sample means, and confidence interval error bars.</p>",
            sep = ""
          )),
          h5("May 29, 2026"),
          HTML(paste(
            "<p>Upgraded the application environment and Docker container configurations to support modern R and Shiny versions ",
            "with a modernized glassmorphic UI.</p>",
            sep = ""
          ))
        ),
        tabPanel(
          "MCP API",
          h4("Use BoxPlotR directly from an AI assistant"),
          HTML(paste(
            "<p>BoxPlotR provides a public Model Context Protocol service using Streamable HTTP. No account or API key is required.</p>",
            "<ul>",
            "<li><b>Endpoint:</b> <code>https://mcp.chemgrid.org/boxplotr/</code></li>",
            "<li><b>Tool:</b> <code>generate_boxplot</code></li>",
            "<li><b>Authentication:</b> None required.</li>",
            "<li><b>Limits:</b> 5 MiB per dataset, 20 plot generations per client IP per UTC day, and 10 simultaneous plot jobs.</li>",
            "<li><b>Input:</b> Wide or tidy long-format CSV/TSV text in <code>values</code>.</li>",
            "<li><b>Formats:</b> Set <code>output_format</code> to <code>png</code>, <code>svg</code> or <code>pdf</code>. Responses include structured summary statistics and a draft figure legend alongside the image or embedded vector resource.</li>",
            "</ul>",
            "<p>For Illustrator-ready exports, set <code>transparent_background</code> and <code>unfilled_shapes</code> to <code>true</code>.</p><h4>Codex setup</h4>",
            "<pre><code>codex mcp add boxplotr --url https://mcp.chemgrid.org/boxplotr/</code></pre>",
            "<h4>Claude Desktop setup</h4>",
            "<ol><li>Open <b>Customize &rarr; Connectors</b> in Claude Desktop.</li>",
            "<li>Choose <b>Add custom connector</b>. Name it <b>BoxPlotR</b> and enter <code>https://mcp.chemgrid.org/boxplotr/</code>.</li>",
            "<li>Select <b>No sign in</b> and leave headers empty, then add the connector.</li>",
            "<li>Enable BoxPlotR in a conversation and allow <code>generate_boxplot</code>.</li></ol>",
            "<h4>Antigravity setup</h4>",
            "<pre><code>{\n  \"mcpServers\": {\n    \"boxplotr\": {\n      \"serverUrl\": \"https://mcp.chemgrid.org/boxplotr/\"\n    }\n  }\n}</code></pre>",
            "<p><a class=\"btn btn-primary\" href=\"mcp-guide.html\" target=\"_blank\">Open the illustrated MCP guide</a></p>",
            "<h4>Example tool arguments</h4>",
            "<pre><code>{\n  \"values\": \"Control,Treatment\\n1.2,2.4\\n1.5,2.9\\n1.8,3.1\",\n  \"plot_type\": \"boxplot\",\n  \"plot_engine\": \"ggplot2\",\n  \"title\": \"Treatment response\",\n  \"show_points\": true,\n  \"add_means\": true,\n  \"show_significance\": true,\n  \"output_format\": \"png\"\n}</code></pre>",
            "<h4>Privacy and analytics</h4>",
            "<p>The service records privacy-safe usage events. Datasets and raw client addresses are never sent to Google Analytics.</p>",
            sep = ""
          ))
        ),
        tabPanel(
          "FAQ",
          h5("Q: I have trouble editing the graphic files."),
          p(paste(
            "A: For EPS files make sure to 'ungroup' all objects so they ",
            "can be edited independently. In Adobe Illustrator you will ",
            "also need to use the 'release compound path' command.",
            sep = ""
          )),
          h5("Q: How do I install Docker, clone BoxPlotR from GitHub, and run it in a container?"),
          HTML(paste(
            "<p>A: Clone the repository, build the Docker image, and run it on port 3838:</p>",
            "<pre><code>git clone https://github.com/jwildenhain/BoxPlotR.shiny.git\ncd BoxPlotR.shiny\ndocker build -t boxplotr .\ndocker run -d -p 3838:3838 --name boxplotr-app boxplotr</code></pre>",
            "<p>Then open <code>http://localhost:3838</code> in your browser.</p>",
            sep = ""
          )),
          h5("Q: Does BoxPlotR support integration with AI coding assistants (e.g. Claude Desktop, Cursor, Antigravity)?"),
          HTML(paste(
            "<p>A: Yes. Register the public Streamable HTTP endpoint <code>https://mcp.chemgrid.org/boxplotr/</code> or run <code>boxplotr_mcp_server.py</code> locally over stdio. ",
            "See the <a href=\"mcp-guide.html\" target=\"_blank\">illustrated MCP guide</a> for tested examples.</p>",
            sep = ""
          )),
          h5("Q: How can I test the MCP server locally with a JSON-RPC request?"),
          HTML(paste(
            "<p>A: Pipe a single-line JSON-RPC 2.0 <code>tools/call</code> request into <code>boxplotr_mcp_server.py</code>:</p>",
            "<pre><code>echo '{\"jsonrpc\": \"2.0\", \"id\": 1, \"method\": \"tools/call\", \"params\": {\"name\": \"generate_boxplot\", \"arguments\": {\"data_config\": {\"values\": \"SampleA,SampleB\\n12.5,8.9\\n14.2,10.1\\n15.8,11.5\\n13.1,9.4\"}, \"visualization\": {\"plot_type\": \"boxplot\", \"plot_engine\": \"ggplot2\", \"style_guide\": \"economist\", \"orientation\": \"vertical\", \"log_scale\": false}, \"styling\": {\"title\": \"Comparison of Sample A and Sample B\", \"xlab\": \"Group\", \"ylab\": \"Value\", \"colors\": [\"#0ea5e9\", \"#ef4444\"], \"add_grid\": \"y\"}, \"overlays\": {\"show_points\": true, \"point_type\": \"jittered\", \"point_size\": 1.2, \"point_transparency\": 30, \"add_means\": true, \"notch\": true}, \"output_path\": \"assets/mcp_test_plot.png\"}}}' | python3 boxplotr_mcp_server.py</code></pre>",
            sep = ""
          ))
        ),
        id = "tabs1"
      )
    )
  )
))
