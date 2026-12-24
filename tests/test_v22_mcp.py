"""Operational Qualification tests for BoxPlotR v2.2 MCP features."""
import base64
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class MCPv22FeatureTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which("Rscript"), "Rscript is required")
    def test_stdio_rejects_oversized_normalized_groups(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        values = "Group,Value\n" + "\n".join(f"G{i},1" for i in range(101))
        result = self._rpc({"jsonrpc": "2.0", "id": 10, "method": "tools/call", "params": {
            "name": "generate_boxplot", "arguments": {
                "data_config": {"values": values, "data_format": "long", "group_col": "Group", "value_col": "Value"},
                "overlays": {"show_significance": True},
                "output_path": str(Path(directory.name) / "groups.pdf"),
            }}})["result"]
        self.assertTrue(result.get("isError"), result)
        self.assertIn("100 groups", result["content"][0]["text"])

    @unittest.skipUnless(shutil.which("Rscript"), "Rscript is required")
    def test_stdio_rejects_nonpositive_log_data_in_both_engines(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        for engine in ("classic", "ggplot2"):
            result = self._rpc({"jsonrpc": "2.0", "id": 11, "method": "tools/call", "params": {
                "name": "generate_boxplot", "arguments": {
                    "data": "A,B\n-100,10\n1,20\n3,30",
                    "visualization": {"log_scale": True, "plot_engine": engine},
                    "output_path": str(Path(directory.name) / f"{engine}.pdf"),
                }}})["result"]
            self.assertTrue(result.get("isError"), result)
            self.assertIn("strictly positive", result["content"][0]["text"])

    def _rpc(self, payload):
        proc = subprocess.run(
            [sys.executable, str(ROOT / "boxplotr_mcp_server.py")],
            input=json.dumps(payload) + "\n",
            capture_output=True,
            text=True,
            check=True,
        )
        return json.loads(proc.stdout)

    def test_tools_list_advertises_v22_parameters_and_wide_example(self):
        resp = self._rpc({"jsonrpc": "2.0", "id": 1, "method": "tools/list"})
        tool = resp["result"]["tools"][0]
        props = tool["inputSchema"]["properties"]
        self.assertIn("raincloud", props["visualization"]["properties"]["plot_type"]["enum"])
        self.assertIn("data_format", props["data_config"]["properties"])
        self.assertIn("color_palette", props["styling"]["properties"])
        self.assertIn("show_significance", props["overlays"]["properties"])
        example_vals = tool["examples"][0]["arguments"]["data_config"]["values"]
        self.assertTrue(example_vals.startswith("SampleA,SampleB"))

    @unittest.skipUnless(shutil.which("Rscript"), "Rscript is required")
    def test_stdio_raincloud_long_format_significance_and_summary_json(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            out_png = Path(tmpdir) / "raincloud.png"
            long_csv = "\n".join([
                "Group,Value",
                "Control,10.1", "Control,11.2", "Control,9.8", "Control,10.5", "Control,11.0",
                "Treated,22.4", "Treated,24.1", "Treated,23.5", "Treated,25.0", "Treated,21.9",
                "HighDose,35.2", "HighDose,36.8", "HighDose,34.9", "HighDose,37.1", "HighDose,35.5",
            ])
            resp = self._rpc({
                "jsonrpc": "2.0",
                "id": 2,
                "method": "tools/call",
                "params": {
                    "name": "generate_boxplot",
                    "arguments": {
                        "data_config": {
                            "values": long_csv,
                            "data_format": "long",
                            "group_col": "Group",
                            "value_col": "Value",
                            "group_order": "median_asc",
                        },
                        "visualization": {
                            "plot_type": "raincloud",
                            "plot_engine": "ggplot2",
                            "style_guide": "nature",
                        },
                        "styling": {
                            "title": "Raincloud Long Format OQ",
                            "color_palette": "okabe_ito",
                            "rotate_labels": True,
                            "width": 7,
                            "height": 5,
                            "dpi": 150,
                        },
                        "overlays": {
                            "show_n": True,
                            "ref_lines": "20:Cutoff",
                            "show_significance": True,
                            "sig_test": "wilcox",
                            "sig_adjust": "BH",
                        },
                        "output_path": str(out_png),
                    },
                },
            })
            result = resp["result"]
            self.assertFalse(result.get("isError"), result)
            text = result["content"][0]["text"]
            self.assertIn("Summary statistics (JSON):", text)
            summary_json = json.loads(text.split("Summary statistics (JSON):\n", 1)[1])
            self.assertEqual(list(summary_json["groups"].keys()), ["Control", "Treated", "HighDose"])
            self.assertIn("figure_legend", summary_json)
            self.assertIn("pairwise", summary_json)
            self.assertEqual(len(summary_json["pairwise"]), 3)
            self.assertIn("omnibus", summary_json)
            img = base64.b64decode(result["content"][1]["data"])
            self.assertTrue(img.startswith(b"\x89PNG\r\n\x1a\n"))
            self.assertTrue(out_png.is_file() and out_png.stat().st_size > 1000)

    @unittest.skipUnless(shutil.which("Rscript"), "Rscript is required")
    def test_stdio_tiff_and_violin_nested_box_with_paired_lines(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            out_tif = Path(tmpdir) / "violin_box.tiff"
            resp = self._rpc({
                "jsonrpc": "2.0",
                "id": 3,
                "method": "tools/call",
                "params": {
                    "name": "generate_boxplot",
                    "arguments": {
                        "data_config": {"values": "Before,After\n10,15\n12,18\n11,16\n14,22\n13,19\n15,24"},
                        "visualization": {
                            "plot_type": "violin",
                            "plot_engine": "ggplot2",
                            "violin_add_box": True,
                        },
                        "styling": {"color_palette": "viridis", "dpi": 150},
                        "overlays": {
                            "paired_lines": True,
                            "show_significance": True,
                            "sig_test": "t_test",
                            "sig_paired": True,
                            "sig_label_type": "p_value",
                        },
                        "output_path": str(out_tif),
                    },
                },
            })
            result = resp["result"]
            self.assertFalse(result.get("isError"), result)
            self.assertTrue(out_tif.is_file() and out_tif.stat().st_size > 1000)


if __name__ == "__main__":
    unittest.main()
