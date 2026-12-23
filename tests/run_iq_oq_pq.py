#!/usr/bin/env python3
"""Formal IQ / OQ / PQ qualification harness for BoxPlotR v2.2 Docker containers.

Executes Installation Qualification (IQ), Operational Qualification (OQ), and
Performance Qualification (PQ) against a live local BoxPlotR Shiny Docker
container (and optional MCP container) and writes a structured JSON evidence report.
"""
import argparse
import asyncio
import json
import math
import pathlib
import secrets
import statistics
import subprocess
import sys
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

import websockets

ROOT = pathlib.Path(__file__).resolve().parents[1]


def run_cmd(cmd, timeout=180):
    t0 = time.monotonic()
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    return {
        "returncode": proc.returncode,
        "stdout": proc.stdout.strip(),
        "stderr": proc.stderr.strip(),
        "duration_s": round(time.monotonic() - t0, 3),
    }


def http_get(url, timeout=15):
    t0 = time.monotonic()
    req = urllib.request.Request(url, headers={"User-Agent": "BoxPlotR-IQ-OQ-PQ/2.2"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        body = resp.read()
        return resp.status, body, round((time.monotonic() - t0) * 1000, 2)


async def shiny_ws_session(base_url, mode="oq_v22", large_rows=5000):
    token_prefix = ""
    try:
        status, body, _ = await asyncio.to_thread(
            http_get, urllib.parse.urljoin(base_url, "__token__"), 10
        )
        if status == 200 and body.strip():
            token_prefix = "t=" + body.decode("utf-8").strip() + "/"
    except Exception:
        pass
    ws_url = (
        base_url.replace("https://", "wss://").replace("http://", "ws://").rstrip("/")
        + "/__sockjs__/"
        + token_prefix
        + "000/"
        + secrets.token_hex(5)
        + "/websocket"
    )
    inputs = json.loads((ROOT / "tests/fixtures/default_inputs.json").read_text())
    inputs.update(pointSize=10, pointTransparency=50)
    output_names = [
        "boxPlot", "boxplotStatsTable", "filetable", "FigureLegend",
        "pairwiseStatsCard", "pairwiseStatsTable", "hoverInfoCard",
        "downloadPlotPDF", "downloadPlotSVG", "downloadPlotEPS",
        "downloadPlotPNG", "downloadPlotTIFF", "downloadRScript",
        "downloadStatsCSV", "downloadPairwiseCSV", "downloadPresetJSON",
    ]
    for name in output_names:
        inputs[f".clientdata_output_{name}_hidden"] = False
    inputs.update({
        ".clientdata_pixelratio": 1,
        ".clientdata_output_boxPlot_width": 750,
        ".clientdata_output_boxPlot_height": 550,
        ".clientdata_url_protocol": "http:",
        ".clientdata_url_hostname": urllib.parse.urlparse(base_url).hostname or "127.0.0.1",
        ".clientdata_url_pathname": "/",
    })

    timings = {}
    downloads = {}

    async with websockets.connect(
        ws_url, origin=base_url.rstrip("/"), open_timeout=20, max_size=20_000_000
    ) as ws:
        assert await asyncio.wait_for(ws.recv(), 20) == "o"
        await ws.send(json.dumps(["0|o|"]))

        async def send(method, data):
            await ws.send(json.dumps(["0|m|" + json.dumps({"method": method, "data": data})]))

        seen = {}

        async def wait_for(keys, expect_error_substr=None, timeout_s=45):
            t0 = time.monotonic()
            values = {}
            errors = {}
            while time.monotonic() - t0 < timeout_s:
                raw = await asyncio.wait_for(ws.recv(), timeout_s)
                if not raw.startswith("a"):
                    continue
                for entry in json.loads(raw[1:]):
                    if not entry.startswith("0|m|"):
                        continue
                    msg = json.loads(entry[4:])
                    values.update(msg.get("values", {}))
                    errors.update(msg.get("errors", {}))
                    seen.update(msg.get("values", {}))
                if expect_error_substr:
                    if "boxPlot" in errors and expect_error_substr in errors["boxPlot"].get("message", ""):
                        return values, errors, round((time.monotonic() - t0) * 1000, 2)
                else:
                    if all(k in values and values[k] is not None for k in keys):
                        if errors:
                            raise AssertionError(f"Unexpected Shiny errors: {errors}")
                        return values, errors, round((time.monotonic() - t0) * 1000, 2)
            raise AssertionError(f"Timeout waiting for keys={keys}; got values={list(values)} errors={errors}")

        # Initial load
        v, _, ms = await wait_for(["boxPlot", "boxplotStatsTable"]) if False else (None, None, None)
        await send("init", inputs)
        v, _, ms = await wait_for(["boxPlot", "boxplotStatsTable"])
        assert v["boxPlot"].get("src"), "Missing initial boxPlot image"
        timings["init_classic_ms"] = ms

        if mode == "pq_worker":
            # Switch to ggplot2 + significance + raincloud, verify PDF & PNG export
            await send("update", {
                "dataInput": "1", "sampleData": "4", "dataFormat": "long",
                "longGroupCol": "Condition", "longValueCol": "Response", "longSubgroupCol": "none",
                "groupOrder": "median_asc", "plotEngine": "ggplot",
                "plotType": "1", "otherPlotType": "2", "colorPalette": "okabe_ito",
                "showSig": True, "sigTest": "wilcox", "sigAdjust": "BH",
            })
            v2, _, ms2 = await wait_for(["boxPlot", "boxplotStatsTable"])
            assert v2["boxPlot"].get("src")
            timings["raincloud_sig_ms"] = ms2

            for dl_name, sig in [("downloadPlotPDF", b"%PDF"), ("downloadPlotPNG", b"\x89PNG\r\n\x1a\n")]:
                target = urllib.parse.urljoin(base_url, seen[dl_name])
                status, blob, dl_ms = await asyncio.to_thread(http_get, target, 30)
                assert status == 200 and blob.startswith(sig), f"{dl_name} invalid"
                downloads[dl_name] = {"bytes": len(blob), "ms": dl_ms}

            await ws.send(json.dumps(["0|c|{}"]))
            return {"timings": timings, "downloads": downloads}

        if mode == "pq_large":
            # 5,000 rows x 5 groups = 25,000 observations
            lines = ["G1,G2,G3,G4,G5"]
            for i in range(large_rows):
                base_v = (i % 97) * 0.1
                lines.append(f"{10+base_v:.2f},{14+base_v:.2f},{18+base_v:.2f},{22+base_v:.2f},{30+base_v:.2f}")
            payload_csv = "\n".join(lines)
            await send("update", {
                "dataInput": "3", "myData": payload_csv, "fileSepP": "auto",
                "dataFormat": "wide", "plotEngine": "ggplot", "plotType": "0",
                "addMeans": True, "showSig": True, "sigTest": "wilcox", "sigAdjust": "BH",
            })
            v_big, _, ms_big = await wait_for(["boxPlot", "boxplotStatsTable"], timeout_s=60)
            assert v_big["boxPlot"].get("src")
            assert f"{large_rows}.00" in v_big["boxplotStatsTable"] or str(large_rows) in v_big["boxplotStatsTable"]
            timings["large_dataset_render_ms"] = ms_big

            target = urllib.parse.urljoin(base_url, seen["downloadPlotPDF"])
            status, blob, dl_ms = await asyncio.to_thread(http_get, target, 45)
            assert status == 200 and blob.startswith(b"%PDF")
            downloads["large_pdf"] = {"bytes": len(blob), "ms": dl_ms}
            await ws.send(json.dumps(["0|c|{}"]))
            return {"rows": large_rows, "cols": 5, "observations": large_rows * 5, "timings": timings, "downloads": downloads}

        # Full OQ v2.2 interactive matrix over real Shiny WebSocket
        # 1. Invalid data rejection & recovery
        await send("update", {"dataInput": "3", "myData": "A,B\n1,bad\n2,4", "fileSepP": "auto"})
        _, _, ms_err = await wait_for(["boxPlot"], expect_error_substr="Non-numeric")
        timings["invalid_rejection_ms"] = ms_err

        # 2. Tab-delimited auto-detect paste + paired lines + reference line + ggplot2 boxplot + varwidth + notches + sig
        tab_data = "Before\tDuring\tAfter\n10\t15\t25\n12\t18\t28\n11\t16\t26\n13\t19\t30\n14\t21\t32\n9\t14\t24"
        await send("update", {
            "dataInput": "3", "myData": tab_data, "fileSepP": "auto",
            "plotEngine": "ggplot", "plotType": "0", "colorPalette": "okabe_ito",
            "showDataPoints": True, "datapointType": "2", "pointTransparency": 35,
            "addMeans": True, "addMeanCI": True, "meanCI": "95",
            "myVarwidth": True, "myNotch": True, "pairedLines": True,
            "refLines": "20:Target", "showNrOfPoints": True,
            "xaxisLabelAngle": True, "showSig": True, "sigTest": "wilcox",
            "sigAdjust": "BH", "sigLabelType": "stars", "expandedStats": True,
        })
        v_bp, _, ms_bp = await wait_for(["boxPlot", "boxplotStatsTable", "FigureLegend", "pairwiseStatsCard"])
        assert "red diamonds" in v_bp["FigureLegend"]
        assert "Mann-Whitney U" in v_bp["FigureLegend"]
        assert "SD" in v_bp["boxplotStatsTable"]
        timings["ggplot_full_boxplot_ms"] = ms_bp

        # 3. Long/tidy Example 4 + Raincloud + median sorting + hover inspector
        await send("update", {
            "dataInput": "1", "sampleData": "4", "dataFormat": "long",
            "longGroupCol": "Condition", "longValueCol": "Response", "longSubgroupCol": "none",
            "groupOrder": "median_desc", "plotType": "1", "otherPlotType": "2",
            "sizePreset": "nature_single", "exportDpi": "300",
            "transparentBackground": True, "unfilledShapes": True,
            "plot_hover": {"x": 1.0, "y": 18.8},
        })
        v_rc, _, ms_rc = await wait_for(["boxPlot", "boxplotStatsTable", "FigureLegend", "hoverInfoCard"])
        assert "Raincloud" in v_rc["FigureLegend"]
        assert "High Dose" in v_rc["hoverInfoCard"]["html"]
        timings["ggplot_raincloud_long_ms"] = ms_rc

        # 4. Violin + nested boxplot in Classic R
        await send("update", {
            "plotEngine": "classic", "plotType": "1", "otherPlotType": "0",
            "violinAddBox": True, "myOrientation": "1",
        })
        v_vb, _, ms_vb = await wait_for(["boxPlot"])
        assert v_vb["boxPlot"].get("src")
        timings["classic_violin_box_horiz_ms"] = ms_vb

        # 5. Download & verify ALL 9 export formats!
        download_checks = [
            ("downloadPlotPDF", lambda b: b.startswith(b"%PDF") and b"%%EOF" in b[-1024:]),
            ("downloadPlotSVG", lambda b: ET.fromstring(b).tag.endswith("svg")),
            ("downloadPlotEPS", lambda b: b.startswith(b"%!PS-Adobe")),
            ("downloadPlotPNG", lambda b: b.startswith(b"\x89PNG\r\n\x1a\n")),
            ("downloadPlotTIFF", lambda b: b[:4] in (b"II*\x00", b"MM\x00*")),
            ("downloadRScript", lambda b: b"library(ggplot2)" in b),
            ("downloadStatsCSV", lambda b: b"Median" in b and b"SD" in b),
            ("downloadPairwiseCSV", lambda b: b"p_adj" in b),
            ("downloadPresetJSON", lambda b: json.loads(b.decode("utf-8")).get("colorPalette") == "okabe_ito"),
        ]
        for dl_name, validator in download_checks:
            assert dl_name in seen, f"Download URL missing for {dl_name}"
            target = urllib.parse.urljoin(base_url, seen[dl_name])
            status, blob, dl_ms = await asyncio.to_thread(http_get, target, 30)
            assert status == 200, f"{dl_name} HTTP {status}"
            assert validator(blob), f"{dl_name} failed validation (len={len(blob)}, head={blob[:60]!r})"
            downloads[dl_name] = {"bytes": len(blob), "ms": dl_ms}

        await ws.send(json.dumps(["0|c|{}"]))
        return {"timings": timings, "downloads": downloads}


def run_iq(container_name, base_url):
    iq = {"checks": []}

    # IQ-1: Container status & health
    inspect = run_cmd([
        "docker", "inspect", "--format",
        "{{.State.Status}}|{{.State.Health.Status}}|{{.Config.Image}}",
        container_name,
    ])
    assert inspect["returncode"] == 0, inspect
    status, health, image = inspect["stdout"].split("|")
    assert status == "running", inspect["stdout"]
    assert health == "healthy", inspect["stdout"]
    iq["checks"].append({"id": "IQ-01", "name": "Container running & healthy", "status": "PASS", "detail": f"{image} ({status}/{health})"})

    # IQ-2: Private files excluded & all v2.2 app files present
    file_check = run_cmd([
        "docker", "exec", container_name, "/bin/sh", "-ec",
        "for p in .local .git .env .Rhistory; do test ! -e /srv/shiny-server/$p; done; "
        "for f in ui.R server.R BoxPlotR_data.R BoxPlotR_functions.R BoxPlotR_stats.R BoxPlotR_plot.R boxplot_stats_Function.R MyVioplot.R MyBeanplot.R; do test -f /srv/shiny-server/$f; done; "
        "echo OK",
    ])
    assert file_check["returncode"] == 0 and file_check["stdout"] == "OK", file_check
    iq["checks"].append({"id": "IQ-02", "name": "Container filesystem & privacy hygiene", "status": "PASS", "detail": "All v2.2 R modules present; .local/.git/.env/.Rhistory absent"})

    # IQ-3: R & required package inventory inside container
    pkg_check = run_cmd([
        "docker", "exec", container_name, "Rscript", "-e",
        'pkgs <- c("shiny","ggplot2","beeswarm","vioplot","beanplot","RColorBrewer","readxl","sm","testthat","jsonlite"); '
        'vers <- sapply(pkgs, function(p) as.character(packageVersion(p))); '
        'cat(jsonlite::toJSON(list(r_version=R.version.string, packages=as.list(vers)), auto_unbox=TRUE))',
    ])
    assert pkg_check["returncode"] == 0, pkg_check
    env_info = json.loads(pkg_check["stdout"])
    iq["environment"] = env_info
    iq["checks"].append({"id": "IQ-03", "name": "R runtime & package versions verified", "status": "PASS", "detail": f"{env_info['r_version']}, Shiny {env_info['packages']['shiny']}, ggplot2 {env_info['packages']['ggplot2']}"})

    # IQ-4: HTTP endpoints & static guides
    endpoints = ["/", "/box-plot-generator.html", "/violin-plot-generator.html", "/publication-ready-plots.html", "/box-plot-whiskers.html", "/mcp-guide.html", "/robots.txt", "/sitemap.xml"]
    latencies = {}
    for ep in endpoints:
        code, body, ms = http_get(base_url.rstrip("/") + ep)
        assert code == 200 and len(body) > 50, (ep, code)
        if ep == "/":
            assert b"v2.2 Modernized" in body
        latencies[ep] = ms
    iq["checks"].append({"id": "IQ-04", "name": "HTTP endpoints & SEO static guides", "status": "PASS", "detail": f"All {len(endpoints)} endpoints HTTP 200 (home {latencies['/']} ms)"})

    return iq


def run_oq(container_name, base_url):
    oq = {"checks": []}

    # OQ-1: Full R testthat suite INSIDE Docker container
    r_tests = run_cmd([
        "docker", "exec", "-w", "/srv/shiny-server", container_name,
        "Rscript", "-e", "res <- testthat::test_dir('tests', reporter='summary', stop_on_failure=TRUE); cat('\nTESTTHAT_OK\n')",
    ], timeout=240)
    assert r_tests["returncode"] == 0 and "TESTTHAT_OK" in r_tests["stdout"], r_tests
    oq["checks"].append({"id": "OQ-01", "name": "In-container R testthat suite (existing + v2.2)", "status": "PASS", "detail": f"All test files passed in {r_tests['duration_s']}s"})

    # OQ-2: Existing live_shiny_session.py regression against container
    legacy_ws = run_cmd([
        sys.executable, str(ROOT / "tests/live_shiny_session.py"),
        "--base", base_url, "--validate",
    ], timeout=120)
    assert legacy_ws["returncode"] == 0, legacy_ws
    oq["checks"].append({"id": "OQ-02", "name": "Legacy WebSocket regression (live_shiny_session.py)", "status": "PASS", "detail": f"Passed in {legacy_ws['duration_s']}s"})

    # OQ-3: Full v2.2 WebSocket functional matrix & all 9 download formats
    ws_res = asyncio.run(shiny_ws_session(base_url, mode="oq_v22"))
    oq["v22_websocket"] = ws_res
    oq["checks"].append({
        "id": "OQ-03",
        "name": "Live WebSocket v2.2 features + all 9 export formats",
        "status": "PASS",
        "detail": f"Verified invalid recovery, tab auto-detect, ggplot2 boxplot+sig+paired+ref, long-format raincloud+hover, classic violin+box, and 9 exports (PDF/SVG/EPS/PNG/TIFF/R/StatsCSV/PairwiseCSV/PresetJSON)",
    })

    # OQ-4: Repo host checks (analytics, admission, SEO, deploy sync, docker context, MCP v2.2)
    host_suites = [
        ("OQ-04a", "Analytics JS regression", ["node", str(ROOT / "tests/test_chemgrid_analytics.cjs")]),
        ("OQ-04b", "Shiny admission limiter regression", ["node", str(ROOT / "deploy/boxplotr_shiny/admission.test.js")]),
        ("OQ-04c", "SEO metadata & guides", [sys.executable, "-m", "unittest", "discover", "-s", str(ROOT / "tests"), "-p", "test_seo.py"]),
        ("OQ-04d", "Deployment sync & rollback guard", [sys.executable, "-m", "unittest", "discover", "-s", str(ROOT / "tests"), "-p", "test_deploy_sync.py"]),
        ("OQ-04e", "Docker build-context hygiene", [sys.executable, "-m", "unittest", "discover", "-s", str(ROOT / "tests"), "-p", "test_docker_context.py"]),
        ("OQ-04f", "MCP v2.2 stdio & summary JSON suite", [sys.executable, "-m", "unittest", "discover", "-s", str(ROOT / "tests"), "-p", "test_v22_mcp.py"]),
    ]
    for cid, name, cmd in host_suites:
        res = run_cmd(cmd, timeout=180)
        assert res["returncode"] == 0, (name, res)
        oq["checks"].append({"id": cid, "name": name, "status": "PASS", "detail": f"Passed in {res['duration_s']}s"})

    return oq


def run_pq(container_name, base_url, concurrency=8, http_requests=20, large_rows=5000):
    pq = {"checks": []}

    # Snapshot container stats before load
    stats_before = run_cmd(["docker", "stats", "--no-stream", "--format", "{{.MemUsage}} | {{.CPUPerc}}", container_name])
    pq["stats_before"] = stats_before["stdout"]

    # PQ-1: Sustained HTTP homepage latency (20 sequential requests)
    http_ms = []
    for _ in range(http_requests):
        code, _, ms = http_get(base_url)
        assert code == 200
        http_ms.append(ms)
    http_ms_sorted = sorted(http_ms)
    p50_http = round(statistics.median(http_ms_sorted), 2)
    p95_http = round(http_ms_sorted[min(len(http_ms_sorted) - 1, math.ceil(0.95 * len(http_ms_sorted)) - 1)], 2)
    pq["http_benchmark"] = {"n": http_requests, "p50_ms": p50_http, "p95_ms": p95_http, "max_ms": max(http_ms_sorted)}
    assert p95_http < 2000, pq["http_benchmark"]
    pq["checks"].append({"id": "PQ-01", "name": f"HTTP homepage latency ({http_requests} requests)", "status": "PASS", "detail": f"p50={p50_http}ms, p95={p95_http}ms, max={max(http_ms_sorted)}ms"})

    # PQ-2: Concurrent WebSocket Shiny sessions
    async def run_concurrent():
        t0 = time.monotonic()
        tasks = [shiny_ws_session(base_url, mode="pq_worker") for _ in range(concurrency)]
        results = await asyncio.gather(*tasks)
        wall_s = round(time.monotonic() - t0, 3)
        return results, wall_s

    conc_results, conc_wall_s = asyncio.run(run_concurrent())
    init_times = sorted(r["timings"]["init_classic_ms"] for r in conc_results)
    rc_times = sorted(r["timings"]["raincloud_sig_ms"] for r in conc_results)
    pdf_times = sorted(r["downloads"]["downloadPlotPDF"]["ms"] for r in conc_results)
    png_times = sorted(r["downloads"]["downloadPlotPNG"]["ms"] for r in conc_results)
    pq["concurrency_benchmark"] = {
        "concurrent_sessions": concurrency,
        "success_count": len(conc_results),
        "wall_time_s": conc_wall_s,
        "init_p50_ms": round(statistics.median(init_times), 1),
        "init_max_ms": max(init_times),
        "raincloud_sig_p50_ms": round(statistics.median(rc_times), 1),
        "raincloud_sig_max_ms": max(rc_times),
        "pdf_download_p50_ms": round(statistics.median(pdf_times), 1),
        "png_download_p50_ms": round(statistics.median(png_times), 1),
    }
    pq["checks"].append({
        "id": "PQ-02",
        "name": f"Concurrent Shiny WebSocket sessions ({concurrency} simultaneous users)",
        "status": "PASS",
        "detail": f"{len(conc_results)}/{concurrency} succeeded in {conc_wall_s}s wall (init p50={pq['concurrency_benchmark']['init_p50_ms']}ms, raincloud+sig p50={pq['concurrency_benchmark']['raincloud_sig_p50_ms']}ms, PDF p50={pq['concurrency_benchmark']['pdf_download_p50_ms']}ms)",
    })

    # PQ-3: Large dataset stress test (5,000 rows x 5 cols = 25,000 data points)
    large_res = asyncio.run(shiny_ws_session(base_url, mode="pq_large", large_rows=large_rows))
    pq["large_dataset_benchmark"] = large_res
    assert large_res["timings"]["large_dataset_render_ms"] < 30000, large_res
    pq["checks"].append({
        "id": "PQ-03",
        "name": f"Large dataset rendering & PDF export ({large_rows} rows x 5 cols = {large_rows*5:,} obs)",
        "status": "PASS",
        "detail": f"Rendered + pairwise stats in {large_res['timings']['large_dataset_render_ms']}ms; PDF exported ({large_res['downloads']['large_pdf']['bytes']:,} bytes in {large_res['downloads']['large_pdf']['ms']}ms)",
    })

    # PQ-4: Post-load resource & stability verification
    stats_after = run_cmd(["docker", "stats", "--no-stream", "--format", "{{.MemUsage}} | {{.CPUPerc}}", container_name])
    health_after = run_cmd(["docker", "inspect", "--format", "{{.State.Status}}|{{.State.Health.Status}}|{{.RestartCount}}", container_name])
    pq["stats_after"] = stats_after["stdout"]
    pq["health_after"] = health_after["stdout"]
    assert health_after["stdout"].startswith("running|healthy|0"), health_after
    pq["checks"].append({
        "id": "PQ-04",
        "name": "Post-load stability, memory & zero restarts",
        "status": "PASS",
        "detail": f"Before: [{pq['stats_before']}] -> After: [{pq['stats_after']}], State: {pq['health_after']}",
    })

    return pq


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--container", default="boxplotr-v22-local")
    parser.add_argument("--base-url", default="http://127.0.0.1:3838/")
    parser.add_argument("--concurrency", type=int, default=8)
    parser.add_argument("--large-rows", type=int, default=5000)
    parser.add_argument("--report-json", required=True)
    args = parser.parse_args()

    started = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    report = {"started_utc": started, "container": args.container, "base_url": args.base_url}

    print("=== Running IQ (Installation Qualification) ===", flush=True)
    report["iq"] = run_iq(args.container, args.base_url)
    for c in report["iq"]["checks"]:
        print(f"  [{c['status']}] {c['id']} {c['name']}: {c['detail']}", flush=True)

    print("=== Running OQ (Operational Qualification) ===", flush=True)
    report["oq"] = run_oq(args.container, args.base_url)
    for c in report["oq"]["checks"]:
        print(f"  [{c['status']}] {c['id']} {c['name']}: {c['detail']}", flush=True)

    print("=== Running PQ (Performance Qualification) ===", flush=True)
    report["pq"] = run_pq(args.container, args.base_url, concurrency=args.concurrency, large_rows=args.large_rows)
    for c in report["pq"]["checks"]:
        print(f"  [{c['status']}] {c['id']} {c['name']}: {c['detail']}", flush=True)

    report["finished_utc"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    report["overall_status"] = "PASS"
    pathlib.Path(args.report_json).parent.mkdir(parents=True, exist_ok=True)
    pathlib.Path(args.report_json).write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(f"\nALL IQ/OQ/PQ CHECKS PASSED. Evidence written to {args.report_json}", flush=True)


if __name__ == "__main__":
    main()
