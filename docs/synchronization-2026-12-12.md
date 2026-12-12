# BoxPlotR synchronization — 12 December 2026

This release reconciles the maintained repository with the application and
operational fixes already running on ChemGrid, and publishes the UI/search
improvements that were previously present only on the feature branch.

## Preserved production changes

`deploy/analytics/chemgrid-analytics.js` is the exact newer production script,
including RegNetLab, rendered-homepage tracking, structural homepage CTA
events, query-safe routes, translated BoxPlotR title handling, and the existing
website/MCP export and search telemetry. Its SHA-256 is
`1271fde1264dd95ee08d20768a824fada9bfa57f3094a0926c6accc383455895`.
The application deployment verifies that hash without rewriting the live script.

The committed input validator and `server.R` match production's December input
fixes. The validator and its callers are published together. The isolated Shiny
service, admission limiter, Apache capacity records and deployment sources are
now tracked. Production's existing service configuration matches these sources;
this release does not rerun their one-time installers or restart other services.

## Packaging and automated checks

Private `.local/`, credential/config directories, virtual environments, env
files and SQLite evidence are excluded from Docker contexts. Private local
evidence and env/SQLite files are also Git-ignored. A real Docker COPY test uses
synthetic fixtures to verify exclusion while retaining application sources.
The freshly built Shiny image was also checked for absence of the actual
workspace's private directories and presence of `BoxPlotR_data.R`.

Local validation completed before the release commit:

- R test directory: ggplot overlays, vioplot edge cases, numeric/missing-value
  validation, pasted/uploaded input recovery, both engines and Excel/log scale.
- Analytics regression: routing, upload/export privacy, search categories,
  RegNetLab, translated titles, rendered-home deduplication, deep routes and CTA
  events. Homepage admission regression also passed.
- Six SEO metadata/content tests; deployment-script syntax checks.
- Three deployment tests: exact synchronization, rollback after a failed probe,
  and refusal to overwrite concurrent application/analytics changes.
- Both Dockerfiles built. MCP worker tests (five) and gateway tests (two)
  passed inside the MCP image. HTTP tests covered 12 CSV/TSV/PNG/SVG/PDF
  combinations, two transparent/unfilled SVG cases and invalid-input rejection.
- The clean Shiny image passed the complete R test directory.
- A real localhost Shiny WebSocket session rendered statistics and plots,
  recovered from invalid/empty-column data, exercised both engines and the
  Excel/log example, and downloaded PDF and SVG files. Browser inspection
  confirmed the updated UI, plotted output, modern engine and transparency
  controls. The browser's download-event observer failed; actual export bytes
  were validated through the WebSocket/HTTP test instead.

`Application checks` adds these source, packaging and R checks to GitHub CI.
The existing MCP container workflow retains its rendering/HTTP checks.

## Deployment provenance

Deployment uses the merged Git commit's archive, retained on the server under
`/var/lib/boxplotr-releases/<commit>/source`. Its `deployment.json` receipt records
the commit, deployed application hashes, analytics hash and rollback location.
The guarded application sync refuses changes made after the private baseline
was captured. Public HTTP, Shiny session/export and shared MCP checks follow
deployment. Production's shared MCP gateway includes other ChemGrid tools;
the BoxPlotR-only container gateway must not replace it.

Private local verification evidence is stored under `.local/sync-20261212/`.
