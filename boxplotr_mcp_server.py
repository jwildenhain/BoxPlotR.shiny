#!/usr/bin/env python3
import sys
import json
import os
import subprocess
import tempfile
import base64
import mimetypes
import re
import time
from datetime import datetime, timezone

APP_DIR = os.path.dirname(os.path.abspath(__file__))

ALLOWED_PLOT_TYPES = ("boxplot", "violin", "beanplot", "raincloud")
ALLOWED_PLOT_ENGINES = ("classic", "ggplot2")
ALLOWED_STYLE_GUIDES = ("none", "nature", "science", "economist", "ft")
ALLOWED_ORIENTATIONS = ("vertical", "horizontal")
ALLOWED_WHISKER_TYPES = ("tukey", "spear", "altman")
ALLOWED_GRIDS = ("none", "both", "x", "y")
ALLOWED_POINT_TYPES = ("normal", "jittered", "beeswarm")
ALLOWED_DATA_FORMATS = ("wide", "long")
ALLOWED_GROUP_ORDERS = (
    "original", "median_asc", "median_desc",
    "mean_asc", "mean_desc", "alpha_asc", "alpha_desc",
)
ALLOWED_PALETTES = (
    "custom", "okabe_ito", "viridis", "paul_tol_bright",
    "paul_tol_muted", "brewer_set2", "brewer_dark2", "brewer_paired", "grayscale",
)
ALLOWED_SIG_TESTS = ("wilcox", "t_test")
ALLOWED_SIG_ADJUST = ("BH", "holm", "bonferroni", "none")
ALLOWED_SIG_LABELS = ("stars", "p_value")


def log(msg):
    sys.stderr.write(f"LOG: {msg}\n")
    sys.stderr.flush()


def file_to_mcp_content(path):
    mime_type, _ = mimetypes.guess_type(path)
    mime_type = mime_type or "application/octet-stream"
    with open(path, "rb") as fh:
        encoded = base64.b64encode(fh.read()).decode("ascii")
    if mime_type.startswith("image/"):
        return {
            "type": "image",
            "data": encoded,
            "mimeType": mime_type
        }
    return {
        "type": "resource",
        "resource": {
            "uri": f"file://{os.path.abspath(path)}",
            "mimeType": mime_type,
            "blob": encoded
        }
    }


def record_usage(arguments, success, started, error_type=None):
    try:
        data_config = arguments.get("data_config", {})
        values = data_config.get("values", arguments.get("data", ""))
        lines = [line for line in values.splitlines() if line.strip()]
        delimiter = "tab" if lines and "\t" in lines[0] else "comma"
        columns = len(lines[0].split("\t" if delimiter == "tab" else ",")) if lines else 0
        visualization = arguments.get("visualization", {})
        output_path = arguments.get("output_path", "")
        event = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "tool": "generate_boxplot",
            "success": bool(success),
            "duration_ms": round((time.monotonic() - started) * 1000),
            "input_bytes": len(values.encode("utf-8")),
            "data_rows": max(0, len(lines) - 1),
            "data_columns": columns,
            "plot_type": visualization.get("plot_type", arguments.get("plot_type", "boxplot")),
            "plot_engine": visualization.get("plot_engine", arguments.get("plot_engine", "classic")),
            "style_guide": visualization.get("style_guide", arguments.get("style_guide", "none")),
            "output_format": os.path.splitext(output_path)[1].lower().lstrip("."),
        }
        if error_type:
            event["error_type"] = error_type
        subprocess.run(
            ["logger", "-t", "boxplotr-mcp-usage", json.dumps(event, separators=(",", ":"))],
            check=False, timeout=2,
        )
    except Exception as telemetry_error:
        log(f"Usage telemetry failed: {type(telemetry_error).__name__}")


def _r_str(value):
    return json.dumps(str(value), ensure_ascii=True)


def generate_plot_with_summary(arguments):
    data_config = arguments.get("data_config", {})
    visualization = arguments.get("visualization", {})
    styling = arguments.get("styling", {})
    overlays = arguments.get("overlays", {})

    data_str = data_config.get("values", arguments.get("data", ""))
    data_format = data_config.get("data_format", arguments.get("data_format", "wide"))
    group_col = data_config.get("group_col", arguments.get("group_col", ""))
    value_col = data_config.get("value_col", arguments.get("value_col", ""))
    subgroup_col = data_config.get("subgroup_col", arguments.get("subgroup_col", "none"))
    group_order = data_config.get("group_order", arguments.get("group_order", "original"))
    output_path = arguments.get("output_path", "")

    plot_type = visualization.get("plot_type", arguments.get("plot_type", "boxplot"))
    plot_engine = visualization.get("plot_engine", arguments.get("plot_engine", "classic"))
    style_guide = visualization.get("style_guide", arguments.get("style_guide", "none"))
    orientation = visualization.get("orientation", arguments.get("orientation", "vertical"))
    log_scale = visualization.get("log_scale", arguments.get("log_scale", False))
    whisker_type = visualization.get("whisker_type", arguments.get("whisker_type", "tukey"))
    violin_add_box = visualization.get("violin_add_box", arguments.get("violin_add_box", False))

    title = styling.get("title", arguments.get("title", ""))
    subtitle = styling.get("subtitle", arguments.get("subtitle", ""))
    xlab = styling.get("xlab", arguments.get("xlab", ""))
    ylab = styling.get("ylab", arguments.get("ylab", ""))
    colors = styling.get("colors", arguments.get("colors", []))
    color_palette = styling.get("color_palette", arguments.get("color_palette", "custom"))
    transparent_background = styling.get("transparent_background", arguments.get("transparent_background", False))
    unfilled_shapes = styling.get("unfilled_shapes", arguments.get("unfilled_shapes", False))
    add_grid = styling.get("add_grid", arguments.get("add_grid", "none"))
    rotate_labels = styling.get("rotate_labels", arguments.get("rotate_labels", False))
    width_in = styling.get("width", arguments.get("width", 8.0))
    height_in = styling.get("height", arguments.get("height", 6.0))
    dpi = styling.get("dpi", arguments.get("dpi", 120))

    show_points = overlays.get("show_points", arguments.get("show_points", False))
    point_type = overlays.get("point_type", arguments.get("point_type", "jittered"))
    point_size = overlays.get("point_size", arguments.get("point_size", 1.0))
    point_transparency = overlays.get("point_transparency", arguments.get("point_transparency", 50))
    add_means = overlays.get("add_means", arguments.get("add_means", False))
    add_mean_ci = overlays.get("add_mean_ci", arguments.get("add_mean_ci", False))
    mean_ci_level = overlays.get("mean_ci_level", arguments.get("mean_ci_level", 95))
    varwidth = overlays.get("varwidth", arguments.get("varwidth", False))
    notch = overlays.get("notch", arguments.get("notch", False))
    show_n = overlays.get("show_n", arguments.get("show_n", False))
    paired_lines = overlays.get("paired_lines", arguments.get("paired_lines", False))
    ref_lines = overlays.get("ref_lines", arguments.get("ref_lines", ""))
    show_significance = overlays.get("show_significance", arguments.get("show_significance", False))
    sig_test = overlays.get("sig_test", arguments.get("sig_test", "wilcox"))
    sig_adjust = overlays.get("sig_adjust", arguments.get("sig_adjust", "BH"))
    sig_label_type = overlays.get("sig_label_type", arguments.get("sig_label_type", "stars"))
    sig_only_significant = overlays.get("sig_only_significant", arguments.get("sig_only_significant", True))
    sig_paired = overlays.get("sig_paired", arguments.get("sig_paired", False))

    # Strict validation
    if not data_str:
        raise ValueError("Missing 'data' or 'data_config.values' argument")
    if not output_path:
        raise ValueError("Missing 'output_path' argument")
    if not isinstance(transparent_background, bool) or not isinstance(unfilled_shapes, bool):
        raise ValueError("transparent_background and unfilled_shapes must be booleans")
    for bool_name, bool_val in (
        ("log_scale", log_scale), ("violin_add_box", violin_add_box),
        ("rotate_labels", rotate_labels), ("show_points", show_points),
        ("add_means", add_means), ("add_mean_ci", add_mean_ci),
        ("varwidth", varwidth), ("notch", notch), ("show_n", show_n),
        ("paired_lines", paired_lines), ("show_significance", show_significance),
        ("sig_only_significant", sig_only_significant), ("sig_paired", sig_paired),
    ):
        if not isinstance(bool_val, bool):
            raise ValueError(f"{bool_name} must be a boolean")

    checks = (
        ("plot_type", plot_type, ALLOWED_PLOT_TYPES),
        ("plot_engine", plot_engine, ALLOWED_PLOT_ENGINES),
        ("style_guide", style_guide, ALLOWED_STYLE_GUIDES),
        ("orientation", orientation, ALLOWED_ORIENTATIONS),
        ("whisker_type", whisker_type, ALLOWED_WHISKER_TYPES),
        ("add_grid", add_grid, ALLOWED_GRIDS),
        ("point_type", point_type, ALLOWED_POINT_TYPES),
        ("data_format", data_format, ALLOWED_DATA_FORMATS),
        ("group_order", group_order, ALLOWED_GROUP_ORDERS),
        ("color_palette", color_palette, ALLOWED_PALETTES),
        ("sig_test", sig_test, ALLOWED_SIG_TESTS),
        ("sig_adjust", sig_adjust, ALLOWED_SIG_ADJUST),
        ("sig_label_type", sig_label_type, ALLOWED_SIG_LABELS),
    )
    for name, value, allowed in checks:
        if value not in allowed:
            raise ValueError(f"Unsupported {name}. Use one of: {', '.join(allowed)}")

    if not isinstance(colors, list) or not all(isinstance(c, str) for c in colors):
        raise ValueError("colors must be a list of strings")
    if not isinstance(point_size, (int, float)) or isinstance(point_size, bool) or point_size <= 0 or point_size > 10:
        raise ValueError("point_size must be a number between 0 and 10")
    if not isinstance(point_transparency, (int, float)) or isinstance(point_transparency, bool) or not 0 <= point_transparency <= 100:
        raise ValueError("point_transparency must be between 0 and 100")
    if mean_ci_level not in (83, 90, 95):
        raise ValueError("mean_ci_level must be 83, 90, or 95")
    if not isinstance(width_in, (int, float)) or isinstance(width_in, bool) or not 2.0 <= width_in <= 20.0:
        raise ValueError("width must be between 2 and 20 inches")
    if not isinstance(height_in, (int, float)) or isinstance(height_in, bool) or not 2.0 <= height_in <= 20.0:
        raise ValueError("height must be between 2 and 20 inches")
    if not isinstance(dpi, (int, float)) or isinstance(dpi, bool) or not 72 <= dpi <= 600:
        raise ValueError("dpi must be between 72 and 600")

    output_path = os.path.abspath(output_path)
    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    output_ext = os.path.splitext(output_path)[1].lower()
    if output_ext not in (".png", ".svg", ".pdf", ".tiff", ".tif"):
        raise ValueError("Unsupported output_path extension. Use .png, .svg, .pdf, or .tiff")

    colors_r = "c(" + ", ".join(_r_str(c) for c in colors) + ")" if colors else "NULL"

    with tempfile.NamedTemporaryFile(suffix=".json", mode="w", delete=False) as sf:
        summary_path = sf.name

    r_code_template = """
app_dir <- __APP_DIR_R__
suppressPackageStartupMessages({
  library(beeswarm)
  library(vioplot)
  library(beanplot)
  library(sm)
  library(RColorBrewer)
})
source(file.path(app_dir, "BoxPlotR_data.R"))
source(file.path(app_dir, "MyVioplot.R"))
source(file.path(app_dir, "BoxPlotR_functions.R"))
source(file.path(app_dir, "boxplot_stats_Function.R"))
source(file.path(app_dir, "BoxPlotR_stats.R"))
source(file.path(app_dir, "BoxPlotR_plot.R"))

# Load and validate data (wide or tidy long format)
data_str <- __DATA_STR__
raw_df <- read.table(text = data_str, sep = __DATA_SEPARATOR__, header = TRUE, fill = TRUE, check.names = FALSE)
if (__DATA_FORMAT__ == "long") {
  cols <- colnames(raw_df)
  num_flags <- vapply(raw_df, is.numeric, logical(1))
  g_col <- __GROUP_COL__
  v_col <- __VALUE_COL__
  s_col <- __SUBGROUP_COL__
  if (!nzchar(g_col)) g_col <- if (any(!num_flags)) cols[which(!num_flags)[1]] else cols[1]
  if (!nzchar(v_col)) {
    vc <- setdiff(cols[num_flags], g_col)
    v_col <- if (length(vc) > 0) vc[1] else setdiff(cols, g_col)[1]
  }
  plot_data <- boxplotr_long_to_wide(raw_df, g_col, v_col, subgroup_col = s_col)
} else {
  plot_data <- boxplotr_numeric_data(raw_df)
}
plot_data <- boxplotr_apply_groups(plot_data, order_mode = __GROUP_ORDER__)

# Colors
my_colours <- __COLORS_R__
pal_cols <- boxplotr_palette_colors(__COLOR_PALETTE__, ncol(plot_data))
if (!is.null(pal_cols)) {
  my_colours <- pal_cols
} else if (is.null(my_colours) || length(my_colours) == 0) {
  my_colours <- brewer.pal(max(3, min(ncol(plot_data), 9)), "Pastel1")
  my_colours <- rep(my_colours, length.out = ncol(plot_data))
} else {
  my_colours <- rep(my_colours, length.out = ncol(plot_data))
}

transparent_background <- __TRANSPARENT_BACKGROUND__
unfilled_shapes <- __UNFILLED_SHAPES__
my_orientation <- __ORIENTATION__
my_log_val <- __LOG_SCALE__
my_range <- switch("__WHISKER_TYPE__", tukey = -1.5, spear = 0, altman = 5)
whisker_num <- switch("__WHISKER_TYPE__", tukey = 0, spear = 1, altman = 2)

# Compute shared statistics & optional pairwise tests
if ("__PLOT_ENGINE__" == "ggplot2") {
  bp_stats <- boxplot(plot_data, range = my_range, plot = FALSE)
} else {
  bp_stats <- boxplot(plot_data, range = my_range, plot = FALSE)
}

pw_tests <- NULL
if (__SHOW_SIGNIFICANCE__) {
  pw_tests <- boxplotr_pairwise_tests(
    plot_data,
    method = __SIG_TEST__,
    p_adjust = __SIG_ADJUST__,
    paired = __SIG_PAIRED__
  )
}

plot_type_code <- if (__PLOT_TYPE__ == "boxplot") "0" else "1"
other_type_code <- switch(__PLOT_TYPE__, violin = "0", beanplot = "1", raincloud = "2", "0")
grid_code <- switch(__ADD_GRID__, none = 0, both = 1, x = 2, y = 3, 0)
pt_code <- switch(__POINT_TYPE__, normal = 0, beeswarm = 1, jittered = 2, 2)

cfg <- list(
  plot_engine = if ("__PLOT_ENGINE__" == "ggplot2") "ggplot" else "classic",
  plot_type = plot_type_code,
  other_plot_type = other_type_code,
  violin_add_box = __VIOLIN_ADD_BOX__,
  bean_plot_median_mean = 0,
  whisker_type = whisker_num,
  my_varwidth = __VARWIDTH__,
  my_notch = __NOTCH__,
  show_data_points = __SHOW_POINTS__,
  datapoint_type = pt_code,
  add_means = __ADD_MEANS__,
  add_mean_ci = __ADD_MEAN_CI__,
  mean_ci = __MEAN_CI_LEVEL__,
  log_scale = my_log_val,
  my_orientation = my_orientation,
  add_grid = grid_code,
  show_nr_of_points = __SHOW_N__,
  style_guide = __STYLE_GUIDE__,
  color_palette = "custom",
  plot_data_points = FALSE,
  nr_of_data_points = 5,
  xaxis_label_angle = __ROTATE_LABELS__,
  paired_lines = __PAIRED_LINES__,
  ref_lines_val = __REF_LINES__,
  show_sig = __SHOW_SIGNIFICANCE__,
  sig_label_type = __SIG_LABEL_TYPE__,
  sig_only_significant = __SIG_ONLY_SIG__,
  cex_title = 14,
  cex_axislabel = 12,
  cex_axis = 10,
  my_title = __TITLE__,
  my_subtitle = __SUBTITLE__,
  my_xlab = __XLAB__,
  my_ylab = __YLAB__,
  ylimit_val = "",
  xlimit_val = "",
  my_colours_val = paste(my_colours, collapse = ","),
  my_other_colours_val = paste(my_colours, collapse = ","),
  point_colors_val = "#334155",
  violin_border = "black",
  bean_border = "black",
  point_transparency = __POINT_TRANSPARENCY__,
  point_size = __POINT_SIZE__ * 10
)

output_path <- __OUTPUT_PATH__
output_ext <- tolower(tools::file_ext(output_path))
width_in <- __WIDTH_IN__
height_in <- __HEIGHT_IN__
dpi_val <- __DPI__

if (output_ext == "png") {
  grDevices::png(
    output_path,
    width = width_in, height = height_in, units = "in", res = dpi_val,
    bg = if (transparent_background) "transparent" else "white"
  )
} else if (output_ext == "svg") {
  grDevices::svg(
    output_path,
    width = width_in, height = height_in,
    bg = if (transparent_background) "transparent" else "white"
  )
} else if (output_ext == "pdf") {
  grDevices::cairo_pdf(
    output_path,
    width = width_in, height = height_in,
    bg = if (transparent_background) "transparent" else "white"
  )
} else if (output_ext %in% c("tiff", "tif")) {
  grDevices::tiff(
    output_path,
    width = width_in, height = height_in, units = "in", res = dpi_val,
    compression = "lzw", bg = "white"
  )
} else {
  stop("Unsupported output extension. Use png, svg, pdf, or tiff.")
}
on.exit(dev.off(), add = TRUE)
boxplotr_render_plot(
  plot_data = plot_data,
  cfg = cfg,
  bp_stats = bp_stats,
  pw_tests = pw_tests,
  transparent_background = transparent_background,
  unfilled_shapes = unfilled_shapes
)

legend_text <- boxplotr_figure_legend(
  stats = bp_stats,
  plot_type = plot_type_code,
  other_plot_type = other_type_code,
  whisker_type = whisker_num,
  add_means = __ADD_MEANS__,
  add_mean_ci = __ADD_MEAN_CI__,
  mean_ci_val = __MEAN_CI_LEVEL__,
  my_varwidth = __VARWIDTH__,
  my_notch = __NOTCH__,
  show_data_points = __SHOW_POINTS__,
  datapoint_type = pt_code,
  violin_add_box = __VIOLIN_ADD_BOX__,
  log_scale = my_log_val,
  paired_lines = __PAIRED_LINES__,
  ref_lines = boxplotr_parse_ref_lines(__REF_LINES__),
  pw_tests = pw_tests,
  show_sig = __SHOW_SIGNIFICANCE__
)

summary_payload <- list(
  groups = boxplotr_summary_list(plot_data, bp_stats, ci_level = __MEAN_CI_LEVEL__),
  figure_legend = legend_text
)
if (!is.null(pw_tests)) {
  summary_payload$omnibus <- pw_tests$omnibus
  summary_payload$pairwise <- pw_tests$pairwise[, c("Group1", "Group2", "Test", "Statistic", "p_raw", "p_adj", "Significance"), drop = FALSE]
}
if (requireNamespace("jsonlite", quietly = TRUE)) {
  writeLines(jsonlite::toJSON(summary_payload, auto_unbox = TRUE, na = "null"), __SUMMARY_PATH__, useBytes = TRUE)
}
"""

    first_line = next((ln for ln in data_str.splitlines() if ln.strip()), "")
    separator = "\t" if "\t" in first_line else (";" if ";" in first_line and "," not in first_line else ",")

    r_code = r_code_template
    replacements = {
        "__APP_DIR_R__": _r_str(APP_DIR),
        "__DATA_SEPARATOR__": _r_str(separator),
        "__DATA_STR__": _r_str(data_str),
        "__DATA_FORMAT__": _r_str(data_format),
        "__GROUP_COL__": _r_str(group_col),
        "__VALUE_COL__": _r_str(value_col),
        "__SUBGROUP_COL__": _r_str(subgroup_col),
        "__GROUP_ORDER__": _r_str(group_order),
        "__COLORS_R__": colors_r,
        "__COLOR_PALETTE__": _r_str(color_palette),
        "__TRANSPARENT_BACKGROUND__": "TRUE" if transparent_background else "FALSE",
        "__UNFILLED_SHAPES__": "TRUE" if unfilled_shapes else "FALSE",
        "__ORIENTATION__": "TRUE" if orientation == "horizontal" else "FALSE",
        "__LOG_SCALE__": "TRUE" if log_scale else "FALSE",
        "__WHISKER_TYPE__": whisker_type,
        "__PLOT_ENGINE__": plot_engine,
        "__PLOT_TYPE__": _r_str(plot_type),
        "__VIOLIN_ADD_BOX__": "TRUE" if violin_add_box else "FALSE",
        "__STYLE_GUIDE__": _r_str(style_guide),
        "__ADD_GRID__": _r_str(add_grid),
        "__ROTATE_LABELS__": "TRUE" if rotate_labels else "FALSE",
        "__TITLE__": _r_str(title),
        "__SUBTITLE__": _r_str(subtitle),
        "__XLAB__": _r_str(xlab),
        "__YLAB__": _r_str(ylab),
        "__VARWIDTH__": "TRUE" if varwidth else "FALSE",
        "__NOTCH__": "TRUE" if notch else "FALSE",
        "__SHOW_POINTS__": "TRUE" if show_points else "FALSE",
        "__POINT_TYPE__": _r_str(point_type),
        "__POINT_SIZE__": str(point_size),
        "__POINT_TRANSPARENCY__": str(point_transparency),
        "__ADD_MEANS__": "TRUE" if add_means else "FALSE",
        "__ADD_MEAN_CI__": "TRUE" if add_mean_ci else "FALSE",
        "__MEAN_CI_LEVEL__": str(mean_ci_level),
        "__SHOW_N__": "TRUE" if show_n else "FALSE",
        "__PAIRED_LINES__": "TRUE" if paired_lines else "FALSE",
        "__REF_LINES__": _r_str(ref_lines),
        "__SHOW_SIGNIFICANCE__": "TRUE" if show_significance else "FALSE",
        "__SIG_TEST__": _r_str(sig_test),
        "__SIG_ADJUST__": _r_str(sig_adjust),
        "__SIG_LABEL_TYPE__": _r_str(sig_label_type),
        "__SIG_ONLY_SIG__": "TRUE" if sig_only_significant else "FALSE",
        "__SIG_PAIRED__": "TRUE" if sig_paired else "FALSE",
        "__OUTPUT_PATH__": _r_str(output_path),
        "__SUMMARY_PATH__": _r_str(summary_path),
        "__WIDTH_IN__": str(float(width_in)),
        "__HEIGHT_IN__": str(float(height_in)),
        "__DPI__": str(int(round(dpi))),
    }
    # Substitute template tokens once: inserted user text must remain literal.
    r_code = re.sub("|".join(map(re.escape, replacements)),
                    lambda match: replacements[match.group(0)], r_code)

    with tempfile.NamedTemporaryFile(suffix=".R", mode="w", delete=False) as f:
        f.write(r_code)
        temp_script_path = f.name

    try:
        log(f"Running Rscript on {temp_script_path}")
        result = subprocess.run(
            ["Rscript", temp_script_path],
            capture_output=True,
            text=True,
            timeout=110,
            env={"PATH": "/usr/local/bin:/usr/bin:/bin", "LANG": "C.UTF-8"},
        )
        if result.returncode != 0:
            log(f"Rscript failed: {result.stderr}")
            raise RuntimeError(f"R plotting failed: {result.stderr}")
        summary = None
        if os.path.exists(summary_path) and os.path.getsize(summary_path) > 0:
            try:
                with open(summary_path, "r", encoding="utf-8") as sf:
                    summary = json.load(sf)
            except Exception:
                summary = None
        log(f"Plot successfully generated and saved to {output_path}")
        return output_path, summary
    finally:
        if os.path.exists(temp_script_path):
            os.remove(temp_script_path)
        if os.path.exists(summary_path):
            os.remove(summary_path)


def generate_plot(arguments):
    output_path, _ = generate_plot_with_summary(arguments)
    return output_path


def main():
    log("BoxPlotR MCP Server v2.2 starting...")
    while True:
        try:
            line = sys.stdin.readline()
            if not line:
                break

            message = json.loads(line)
            method = message.get("method")
            msg_id = message.get("id")

            if method == "initialize":
                response = {
                    "jsonrpc": "2.0",
                    "id": msg_id,
                    "result": {
                        "protocolVersion": "2024-11-05",
                        "capabilities": {
                            "tools": {}
                        },
                        "serverInfo": {
                            "name": "boxplotr-mcp-server",
                            "version": "2.2.0"
                        }
                    }
                }
                sys.stdout.write(json.dumps(response) + "\n")
                sys.stdout.flush()

            elif method == "notifications/initialized":
                pass

            elif method == "tools/list":
                response = {
                    "jsonrpc": "2.0",
                    "id": msg_id,
                    "result": {
                        "tools": [
                            {
                                "name": "generate_boxplot",
                                "description": "Generates a publication-quality box plot, violin plot, bean plot, or raincloud plot using the BoxPlotR v2.2 backend, returning the figure and structured summary statistics.",
                                "inputSchema": {
                                    "type": "object",
                                    "properties": {
                                        "data_config": {
                                            "type": "object",
                                            "description": "Input data configuration",
                                            "properties": {
                                                "values": {
                                                    "type": "string",
                                                    "description": "CSV or TSV data string (wide format: one numeric sample per column; or tidy long format when data_format='long')"
                                                },
                                                "data_format": {
                                                    "type": "string",
                                                    "enum": list(ALLOWED_DATA_FORMATS),
                                                    "default": "wide",
                                                    "description": "Table layout: 'wide' (default) or 'long' (tidy Group + Value columns)"
                                                },
                                                "group_col": {"type": "string", "description": "Grouping column name when data_format='long'"},
                                                "value_col": {"type": "string", "description": "Numeric value column name when data_format='long'"},
                                                "subgroup_col": {"type": "string", "description": "Optional subgroup column name when data_format='long'"},
                                                "group_order": {
                                                    "type": "string",
                                                    "enum": list(ALLOWED_GROUP_ORDERS),
                                                    "default": "original",
                                                    "description": "Sort order for groups on the axis"
                                                }
                                            },
                                            "required": ["values"]
                                        },
                                        "visualization": {
                                            "type": "object",
                                            "description": "Plot rendering and engine structural parameters",
                                            "properties": {
                                                "plot_type": {
                                                    "type": "string",
                                                    "enum": list(ALLOWED_PLOT_TYPES),
                                                    "description": "The type of plot to generate: boxplot, violin, beanplot, or raincloud"
                                                },
                                                "plot_engine": {
                                                    "type": "string",
                                                    "enum": list(ALLOWED_PLOT_ENGINES),
                                                    "description": "Plotting engine: 'classic' or 'ggplot2' (default: classic)"
                                                },
                                                "style_guide": {
                                                    "type": "string",
                                                    "enum": list(ALLOWED_STYLE_GUIDES),
                                                    "description": "Visual preset style guide (default: none)"
                                                },
                                                "orientation": {
                                                    "type": "string",
                                                    "enum": list(ALLOWED_ORIENTATIONS),
                                                    "description": "Orientation of the plot (default: vertical)"
                                                },
                                                "whisker_type": {
                                                    "type": "string",
                                                    "enum": list(ALLOWED_WHISKER_TYPES),
                                                    "description": "Boxplot whiskers: tukey (1.5xIQR), spear (min/max), or altman (5th/95th)"
                                                },
                                                "log_scale": {
                                                    "type": "boolean",
                                                    "description": "Whether to use a logarithmic scale (log10) for the numeric axis"
                                                },
                                                "violin_add_box": {
                                                    "type": "boolean",
                                                    "default": False,
                                                    "description": "For violin plots, nest a slim box plot inside each violin"
                                                }
                                            },
                                            "required": ["plot_type"]
                                        },
                                        "styling": {
                                            "type": "object",
                                            "description": "Custom aesthetic, colorblind palette, size and export properties",
                                            "properties": {
                                                "transparent_background": {"type": "boolean", "default": False, "description": "Remove page and panel backgrounds; supported by PNG, SVG and PDF"},
                                                "unfilled_shapes": {"type": "boolean", "default": False, "description": "Remove shape area fills while keeping outlines and statistical marks"},
                                                "title": {"type": "string", "description": "Main title of the plot"},
                                                "subtitle": {"type": "string", "description": "Subtitle of the plot"},
                                                "xlab": {"type": "string", "description": "X-axis label"},
                                                "ylab": {"type": "string", "description": "Y-axis label"},
                                                "colors": {
                                                    "type": "array",
                                                    "items": {"type": "string"},
                                                    "description": "Array of HEX colors for each sample/condition"
                                                },
                                                "color_palette": {
                                                    "type": "string",
                                                    "enum": list(ALLOWED_PALETTES),
                                                    "default": "custom",
                                                    "description": "Built-in colorblind-safe palette (okabe_ito, viridis, paul_tol_bright, paul_tol_muted, brewer_set2, brewer_dark2, brewer_paired, grayscale)"
                                                },
                                                "add_grid": {
                                                    "type": "string",
                                                    "enum": list(ALLOWED_GRIDS),
                                                    "description": "Background grid: none, both, x, or y"
                                                },
                                                "rotate_labels": {"type": "boolean", "default": False, "description": "Rotate group labels 45 degrees"},
                                                "width": {"type": "number", "default": 8.0, "description": "Output width in inches (2-20)"},
                                                "height": {"type": "number", "default": 6.0, "description": "Output height in inches (2-20)"},
                                                "dpi": {"type": "integer", "default": 120, "description": "Raster DPI for PNG/TIFF outputs (72-600)"}
                                            }
                                        },
                                        "overlays": {
                                            "type": "object",
                                            "description": "Raw data point, paired lines, reference lines, and statistical significance overlays",
                                            "properties": {
                                                "show_points": {"type": "boolean", "description": "Overlay individual data points"},
                                                "point_type": {"type": "string", "enum": list(ALLOWED_POINT_TYPES), "description": "Arrangement for points (default: jittered)"},
                                                "point_size": {"type": "number", "description": "Size factor for plotted points"},
                                                "point_transparency": {"type": "number", "description": "Transparency 0 (opaque) to 100 (invisible), default 50"},
                                                "add_means": {"type": "boolean", "description": "Plot sample means as red diamonds"},
                                                "add_mean_ci": {"type": "boolean", "description": "Add confidence interval error bars for means"},
                                                "mean_ci_level": {"type": "integer", "enum": [83, 90, 95], "description": "Mean CI percentage (default: 95)"},
                                                "varwidth": {"type": "boolean", "description": "Scale box widths proportionally to sqrt(n)"},
                                                "notch": {"type": "boolean", "description": "Add median confidence notches"},
                                                "show_n": {"type": "boolean", "default": False, "description": "Annotate each group with sample count n="},
                                                "paired_lines": {"type": "boolean", "default": False, "description": "Connect paired observations across groups by row index"},
                                                "ref_lines": {"type": "string", "description": "Comma-separated reference lines, e.g. '0:Baseline, 50:Cutoff'"},
                                                "show_significance": {"type": "boolean", "default": False, "description": "Run pairwise significance tests and draw p-value brackets"},
                                                "sig_test": {"type": "string", "enum": list(ALLOWED_SIG_TESTS), "default": "wilcox", "description": "Pairwise test: 'wilcox' (Mann-Whitney/Kruskal-Wallis) or 't_test' (Welch t/ANOVA)"},
                                                "sig_adjust": {"type": "string", "enum": list(ALLOWED_SIG_ADJUST), "default": "BH", "description": "Multiple testing correction: BH, holm, bonferroni, or none"},
                                                "sig_label_type": {"type": "string", "enum": list(ALLOWED_SIG_LABELS), "default": "stars", "description": "Bracket label style: stars or p_value"},
                                                "sig_only_significant": {"type": "boolean", "default": True, "description": "Only draw brackets with adjusted p < 0.05"},
                                                "sig_paired": {"type": "boolean", "default": False, "description": "Use paired statistical tests across matched rows"}
                                            }
                                        },
                                        "output_path": {
                                            "type": "string",
                                            "description": "Absolute path ending in .png, .svg, .pdf, or .tiff where the plot is saved"
                                        }
                                    },
                                    "required": ["data_config", "visualization", "output_path"]
                                },
                                "examples": [
                                    {
                                        "arguments": {
                                            "data_config": {
                                                "values": "SampleA,SampleB\n12.5,8.9\n14.2,10.1\n15.8,11.5\n13.1,9.4"
                                            },
                                            "visualization": {
                                                "plot_type": "boxplot",
                                                "plot_engine": "ggplot2",
                                                "style_guide": "economist",
                                                "orientation": "vertical",
                                                "log_scale": False
                                            },
                                            "styling": {
                                                "title": "Comparison of Sample A and Sample B",
                                                "xlab": "Group",
                                                "ylab": "Value",
                                                "colors": ["#0ea5e9", "#ef4444"],
                                                "add_grid": "y"
                                            },
                                            "overlays": {
                                                "show_points": True,
                                                "point_type": "jittered",
                                                "point_size": 1.2,
                                                "point_transparency": 30,
                                                "add_means": True,
                                                "notch": True,
                                                "show_significance": True
                                            },
                                            "output_path": "/absolute/path/to/output_plot.png"
                                        }
                                    }
                                ]
                            }
                        ]
                    }
                }
                sys.stdout.write(json.dumps(response) + "\n")
                sys.stdout.flush()

            elif method == "tools/call":
                params = message.get("params", {})
                tool_name = params.get("name")
                arguments = params.get("arguments", {})

                if tool_name == "generate_boxplot":
                    started = time.monotonic()
                    try:
                        saved_path, summary = generate_plot_with_summary(arguments)
                        record_usage(arguments, True, started)
                        summary_text = f"Successfully generated plot and saved to {saved_path}"
                        if summary:
                            summary_text += "\n\nSummary statistics (JSON):\n" + json.dumps(summary, indent=2)
                        response = {
                            "jsonrpc": "2.0",
                            "id": msg_id,
                            "result": {
                                "content": [
                                    {"type": "text", "text": summary_text},
                                    file_to_mcp_content(saved_path),
                                ]
                            }
                        }
                    except Exception as e:
                        record_usage(arguments, False, started, type(e).__name__)
                        response = {
                            "jsonrpc": "2.0",
                            "id": msg_id,
                            "result": {
                                "content": [
                                    {"type": "text", "text": f"Error generating plot: {str(e)}"}
                                ],
                                "isError": True
                            }
                        }
                else:
                    response = {
                        "jsonrpc": "2.0",
                        "id": msg_id,
                        "error": {
                            "code": -32601,
                            "message": f"Method/tool not found: {tool_name}"
                        }
                    }

                sys.stdout.write(json.dumps(response) + "\n")
                sys.stdout.flush()

        except Exception as e:
            log(f"Error processing message: {e}")


if __name__ == "__main__":
    main()
