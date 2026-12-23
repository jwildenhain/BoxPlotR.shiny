#!/usr/bin/env python3
"""Operational Qualification tests for BoxPlotR v2.2 public HTTP MCP container."""
import argparse
import base64
import json
import urllib.request


def run(mcp_url, health_url):
    def post(payload):
        req = urllib.request.Request(
            mcp_url,
            data=json.dumps(payload).encode(),
            headers={"Content-Type": "application/json", "Accept": "application/json, text/event-stream"},
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=130) as resp:
            return json.load(resp)

    with urllib.request.urlopen(health_url, timeout=5) as resp:
        health = json.load(resp)
    assert health["status"] == "ok" and health.get("version") == "2.2.0", health

    tools = post({"jsonrpc": "2.0", "id": 1, "method": "tools/list"})["result"]["tools"]
    props = next(t for t in tools if t["name"] == "generate_boxplot")["inputSchema"]["properties"]
    for field in (
        "color_palette", "notch", "varwidth", "add_mean_ci", "mean_ci_level",
        "show_n", "point_type", "subtitle", "add_grid", "rotate_labels",
        "violin_add_box", "paired_lines", "ref_lines", "show_significance",
        "sig_test", "sig_adjust", "data_format", "group_order", "width", "height", "dpi",
    ):
        assert field in props, f"Missing v2.2 public MCP property: {field}"

    # 1. Long-format tidy CSV + Raincloud + Okabe-Ito + Significance + Summary JSON
    long_csv = "\n".join([
        "Condition,Response",
        "Control,10.1", "Control,10.8", "Control,9.9", "Control,11.0", "Control,10.4",
        "Drug,24.5", "Drug,25.2", "Drug,23.8", "Drug,26.1", "Drug,24.9",
        "Combo,38.0", "Combo,39.4", "Combo,37.2", "Combo,40.1", "Combo,38.6",
    ])
    res_rc = post({"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {
        "name": "generate_boxplot",
        "arguments": {
            "values": long_csv,
            "data_format": "long",
            "group_col": "Condition",
            "value_col": "Response",
            "group_order": "median_asc",
            "plot_type": "raincloud",
            "plot_engine": "ggplot2",
            "style_guide": "nature",
            "color_palette": "okabe_ito",
            "show_n": True,
            "ref_lines": "20:Target",
            "show_significance": True,
            "sig_test": "wilcox",
            "sig_adjust": "BH",
            "width": 7.0,
            "height": 5.0,
            "dpi": 150,
            "output_format": "png",
        },
    }})["result"]
    assert not res_rc.get("isError"), res_rc
    txt = res_rc["content"][0]["text"]
    assert "Summary statistics (JSON):" in txt
    summary = json.loads(txt.split("Summary statistics (JSON):\n", 1)[1])
    assert list(summary["groups"].keys()) == ["Control", "Drug", "Combo"], summary["groups"]
    assert len(summary["pairwise"]) == 3
    assert summary["omnibus"]["method"] == "Kruskal-Wallis"
    assert "Raincloud" in summary["figure_legend"]
    img = base64.b64decode(res_rc["content"][1]["data"], validate=True)
    assert img.startswith(b"\x89PNG\r\n\x1a\n") and len(img) > 5000
    print(f"PASS public HTTP MCP v2.2 raincloud+long+sig+stats PNG ({len(img)} bytes)", flush=True)

    # 2. Boxplot with notches, varwidth, mean CI, paired lines, PDF output
    res_bp = post({"jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": {
        "name": "generate_boxplot",
        "arguments": {
            "values": "Baseline,Treated\n10,18\n12,21\n11,19\n13,24\n14,26\n9,17",
            "plot_type": "boxplot",
            "plot_engine": "ggplot2",
            "style_guide": "science",
            "notch": True,
            "varwidth": True,
            "add_means": True,
            "add_mean_ci": True,
            "mean_ci_level": 95,
            "show_points": True,
            "point_type": "jittered",
            "paired_lines": True,
            "show_significance": True,
            "sig_test": "t_test",
            "sig_label_type": "p_value",
            "output_format": "pdf",
        },
    }})["result"]
    assert not res_bp.get("isError"), res_bp
    pdf = base64.b64decode(res_bp["content"][1]["resource"]["blob"], validate=True)
    assert pdf.startswith(b"%PDF") and b"%%EOF" in pdf[-1024:]
    print(f"PASS public HTTP MCP v2.2 boxplot+notch+varwidth+CI+paired+sig PDF ({len(pdf)} bytes)", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base_url", nargs="?", default="http://127.0.0.1:18765")
    args = parser.parse_args()
    run(args.base_url.rstrip("/") + "/mcp/", args.base_url.rstrip("/") + "/health")
