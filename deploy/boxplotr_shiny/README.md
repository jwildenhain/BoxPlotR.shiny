# BoxPlotR availability deployment

Deployed to TyersChem2 on 20 November 2026 (UTC), following investigation of
homepage bursts exhausting Shiny's 30 active/pending session allowance.

Apache subsequently migrated to event MPM on 7 December. See the
[availability deployment history](../availability/README.md) for the current
shared capacity settings; the prefork figures below describe the November
cutover, not the current Apache configuration.

## Runtime

- `boxplotr-shiny.service` serves only `/boxplotr` on `127.0.0.1:3839`.
- `/opt/boxplotr-shiny-server/lib` is an isolated copy of Shiny Server
  1.5.23.1030's JavaScript. Other runtime resources are symlinked to the installed
  `/opt/shiny-server` distribution. The application source remains at
  `/srv/shiny-server/boxplotr`.
- The copied HTTP proxy releases unanswered session reservations after **15
  seconds**, rather than 45. This is not an inactivity timeout for established
  sessions. A slower browser may still connect after its reservation expires if
  capacity remains available.
- Homepage admission allows a burst of six requests per client IP, refilling
  one request every five seconds. Excess requests receive HTTP 429 with
  `Retry-After: 5` and `Cache-Control: no-store`, before acquiring a Shiny worker.
  Assets, uploads, downloads and established SockJS sessions are not limited.
- Apache appends the real client to `X-Forwarded-For`; only the final valid IP
  from a loopback proxy is trusted. Users sharing a public IP share this limit.
- The 30-session ceiling remains. This mitigates single-source homepage bursts;
  it does not promise unlimited capacity or protection from distributed traffic.

The shared `shiny-server.service`, port 3838, installed JavaScript and existing
configuration were not changed or restarted. Apache's 48-worker prefork limit
was retained: its existing configuration explicitly bounds concurrent database
work. Apache used a graceful reload. This change does not remove the shared
Apache capacity ceiling; monitor for further MaxRequestWorkers events before
planning a separate PHP-FPM/event-MPM migration or frontend isolation.

## Deployment and maintenance

`install.py` stages the isolated runtime and starts the new service. It refuses
to overwrite an existing runtime and checks the expected patch anchors.
`switch_routes.py` backs up and switches the BoxPlotR-specific proxy directives
in five virtual hosts, validates Apache configuration, and reloads gracefully.
It restores the previous configuration if validation or reload fails.

Canonical hostname routes, ChemGrid `/boxplotr/` routes, and the legacy Shiny
HTTPS `/boxplotr/` routes point to port 3839. Existing HTTP legacy redirects
remain. All other app proxy destinations remain unchanged.

Server deployment bundle:
`/var/lib/boxplotr-availability-20261119` (investigation date in directory name).
Apache backup:
`/var/lib/boxplotr-availability-20261119/apache-backup-20261120T000133Z`.

When upgrading Shiny Server, review/rebase the isolated `lib` copy and retest it
against the upgraded symlinked dependencies. Do not silently reuse this copied
JavaScript indefinitely. Restart only `boxplotr-shiny` for its runtime changes.
Application worker logs are in `/var/log/boxplotr-shiny`; server events are in
`journalctl -u boxplotr-shiny`. The service is enabled at boot.

## Rollback

For application-only releases, `sync_release.py` accepts an extracted, reviewed
Git archive and a private JSON baseline mapping each deployed application path
to its pre-deployment SHA-256 (or `null` for a new file). The `@analytics` entry
must match both the live shared script and the release's analytics source.
It refuses concurrent drift before writing, backs up changed files, replaces
them atomically, touches only the application's `restart.txt`, and probes the
public UI. A failed probe restores existing files and removes newly added
files. It never replaces the shared gateway or the analytics script.

Store Git archives and deployment receipts under
`/var/lib/boxplotr-releases/<full-commit>/`; store rollback files under
`/var/backups/boxplotr-sync-<release>/`. Keep the baseline outside Git and Docker
contexts. The script requires root and a full commit SHA. Example, after
extracting the matching Git archive into the release's `source` directory:

```sh
sudo python3 source/deploy/boxplotr_shiny/sync_release.py \
  --source source --baseline /path/to/private-before.json \
  --backup /var/backups/boxplotr-sync-RELEASE --commit FULL_COMMIT_SHA
```

For a later failure found by a deeper check, restore the changed files listed
in the backup's `before.json` (remove files marked `existed: false`) and touch
the application's `restart.txt` again. This application rollback does not change
Apache, the Shiny runtime, or other tools.

Restore the five backed-up virtual-host files to their existing resolved paths
under `/etc/apache2/sites-available`, run `apachectl configtest`, and gracefully
reload Apache. The original Shiny server and app remain available on port 3838.
Let active connections drain before stopping `boxplotr-shiny`; stopping it
disconnects its sessions. Do not restart the shared Shiny server for rollback.

## Validation

- `node admission.test.js`: burst, refill, independent visitors, forwarding
  spoof protection, non-proxy identity handling, and idle recovery passed.
- Before public cutover, a 40-request single-client burst on port 3839 returned
  six HTTP 200 and 34 HTTP 429. A separate visitor and static assets returned 200.
- Before cutover, deliberately filled the isolated server's 30 pending slots;
  the next request received 503 and capacity recovered after a 16-second wait.
  This capacity test was not performed on the public/shared service.
- After cutover, 20 public requests with changing spoofed forwarded addresses
  returned six HTTP 200 and 14 HTTP 429, with no 503.
- Browser test loaded the app, selected sample data, and visibly rendered a
  plot after the reservation interval. This verifies a working interactive
  session, beyond just an HTTP homepage response.
- Immediate checks returned 200 for BoxPlotR, its ChemGrid path, CheckerboardR,
  GrowthCurve, ChemGrid, MolClass and the BoxPlotR MCP health endpoint.
- Apache PID 2322731 and shared Shiny PID 2323094 were unchanged across cutover.
- Ten follow-up rounds at 15-second intervals checked six public endpoints
  (BoxPlotR and the five neighbouring endpoints above): all 60 returned HTTP
  200. BoxPlotR response times were 0.181–0.545 seconds in these rounds.
- The direct-IP BoxPlotR path returned 200. Final legacy HTTPS checks exposed a
  pre-existing certificate mismatch: `shiny.chemgrid.org` was a configured alias
  but absent from the certificate SANs. This is distinct from capacity failures.
- Expanded the existing `shiny.198.58.117.28.nip.io` certificate to retain that
  hostname and add `shiny.chemgrid.org`, using the existing Certbot Apache
  authenticator and renewal setup. The new certificate expires 17 February 2027.
  No main ChemGrid certificate was replaced. Apache was reloaded gracefully.
- Final certificate-validating requests to both legacy HTTPS hostnames and all
  six main endpoints returned 200. Both shared service PIDs remained unchanged
  and the isolated service had zero restarts.

Original installed HTTP proxy SHA-256:
`f7da13f23e05da1bcf7f14f39bc5db9ae277f942d3545acac229518d0514d7f0`.
Patched isolated HTTP proxy SHA-256:
`cb7d78bd6e5ee7e82ae3f6f5dd0d90d075f07be3e91913ce1c5de984d193904f`.
