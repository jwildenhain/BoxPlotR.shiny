# TyersChem2 Apache capacity and availability evidence

## Capacity and input fixes deployed: 7 December, 16:12 UTC

Production now runs **event MPM**, with 256 request threads (32 per child,
eight active children maximum). ServerLimit 16 leaves room for gracefully
draining generations. PHP-FPM remains ondemand with **four children**;
shared Shiny and PHP-FPM PIDs were unchanged by the successful cutover.
Idle keep-alive connections can be handled asynchronously instead of occupying
one prefork process each. The 20-second incomplete-TLS-handshake guard remains.
This is bounded capacity, not a guarantee against arbitrary or heavy R/DB load.

Before cutover, a private copy of all Apache vhosts ran event MPM on loopback
18086/18443. TLS-verified checks passed, including ChemGrid database health and
WHI5 gene search, BoxPlotR, CheckerboardR, GrowthCurve, MolClass, MCP, MedBase,
RegNetLab and the legacy Shiny route. With 160 partial HTTP requests held,
staging reached 161 busy workers while app checks still passed.

After deployment, the live test reached **163 busy workers**. All nine tested
app/API endpoints returned 200 both under load and after release; measured
available RAM under load was 1,303,024 KiB. These are connection-capacity tests,
not 160 simultaneous scientific analyses. Private evidence:
`/var/lib/tyerschem-availability/event-20261207/live-capacity.json`.

BoxPlotR now validates imported and pasted tables before plotting or statistics.
Text, date columns, empty data/columns and infinite values receive actionable
Shiny validation messages. Valid numbers and ordinary missing values are
preserved without silent coercion or column deletion. Parser/Excel failures get
safe instructions rather than raw errors. EPS devices now close on errors too.
Changes: `BoxPlotR_data.R` and `server.R`.

Local unit/full-Shiny regression tests passed, including recovery in the same
session, both engines, CSV parsing/uploads and the Excel/log-scale example.
The initial production test invocation found no testthat package; the same
assertions were run with a base-R harness against production's installed
packages in a private app copy, without installing packages. A live public
Shiny WebSocket regression verified non-numeric/empty-column messages,
correction/recovery, both engines, numerical statistics, Excel example and
PDF/SVG export responses. This run used the Shiny protocol, not new manual
browser UI coverage. Live CheckerboardR and GrowthCurve WebSocket session
handshakes also passed; their scientific workflows were not exhaustively tested.

The transition required a brief Apache restart and isolated BoxPlotR restart;
existing connections could be interrupted. The first configuration attempt
was stopped before public restart because a2dismod left the regular-file
prefork config behind; it was restored and explicit handling added. The next
attempt automatically rolled back on a transient connection-refused 503:
systemd reported the Node service started before it bound port 3839. The final
cutover used an explicit backend-readiness gate and completed its restart and
HTTP checks in 4.78 seconds (not a measured external outage duration). All nine
host checks passed. These deployment transients must not be hidden in uptime
comparisons. The temporary ten-second stop deadline was removed afterward.

Rollback evidence is in `event-20261207/before/`: original server.R,
prefork.active.conf and event.available.conf. Restoring prefork requires a
restart, not a graceful reload: disable the event load/config links, restore
the prefork load link and saved active regular config, restore event.available,
configtest, then restart Apache. Restore server.R and restart only isolated
BoxPlotR to revert validation. The helper can remain unused after rollback.
Staging listeners were stopped. Scripts are one-time deployment records,
not unattended repeatable installers. No analytics tracking code changed.

## Hardening follow-up: 7 December 2026

Apache logged another genuine MaxRequestWorkers event on 6 December at
19:27:05 UTC. The 128-process limit is still a finite shared capacity ceiling;
this follow-up does not claim to eliminate saturation.

At 15:25:20 UTC, enabled `tyerschem-connection-hardening.conf` with
`RequestReadTimeout handshake=20`, following a single-connection test in which
an incomplete TLS handshake remained open beyond 24 seconds. This bounds the
handshake stage only. Existing header/body, upload and backend timeouts remain
inherited; established WebSockets do not perform another initial handshake.
The change uses a graceful Apache reload, without restarting Shiny or FPM.
All seven immediate endpoint checks returned 200.
The same incomplete-handshake test after deployment closed at 20.76 seconds.
Worker-state persistence was verified live; isolated collector tests covered
both successful sampling and recording a status-read timeout.

The existing five-minute collector now stores aggregate Apache scoreboard
states in `worker_states`, plus an explicit collection error when unavailable.
It records no client IPs or request URLs. This helps distinguish reading,
keepalive, writing and graceful-drain workers, but five-minute samples can miss
short bursts. Existing historical tables and probe cadence are preserved.

Backup/staging: `/var/lib/tyerschem-availability/hardening-20261207`.
Rollback: `a2disconf tyerschem-connection-hardening`, `apachectl configtest`,
then `systemctl reload apache2`. The previous collector is `availability.before.py`
in that directory; restoring it leaves the additive worker-state table intact.

Findings at 15:25 UTC (addressed by the later deployment above): production R logs contain non-numeric-data errors in
boxplot statistics and plotting. Clear import validation is needed; these
errors have not been established as the cause of the Analytics decline.
Event-MPM migration could reduce idle-connection process usage, but requires
a separate compatibility/drain plan; raising the prefork limit further was
not justified with approximately 1.2 GiB available RAM and full swap.

## Deployment: 20 November 2026

At 00:21:02 UTC the production Apache parent was gracefully reloaded to use
PHP-FPM 8.5.4, matching the installed PHP version. PHP-FPM is limited to four
children; Apache prefork now allows 128 workers instead of 48. This separates
database concurrency from long-lived proxy connection capacity. New Apache
children no longer load mod_php; observed RSS during the connection test was
about 13 MiB versus about 30–33 MiB before migration. RSS includes shared pages
and is not an additive estimate of total physical memory.

Apache stayed in prefork mode to avoid a disruptive MPM switch. Event MPM may be
a future improvement, but it was not installed as part of this change. The
main Apache PID (2322731), shared Shiny PID (2323094), and isolated BoxPlotR PID
(406853) remained unchanged. Existing application code, data, proxies and TLS
configuration were preserved. The temporary staging listener on 127.0.0.1:8086
was disabled at cutover.

The FPM pool uses `ondemand`, `pm.max_children=4`, a 30-second process idle
timeout and 500 requests per child. Apache PHP settings and custom
`99-chemgrid.ini` were copied, preserving the effective 512 MiB memory limit,
session directory, extensions and upload limits. No existing packages were
upgraded. The matching FPM package was the sole installation.

## Validation

Before cutover, a loopback-only FPM vhost was compared with live ChemGrid:
homepage, API/database health, search metadata, WHI5 gene search and molecule
directory all returned 200. Deterministic responses matched byte-for-byte.
After migration the browser loaded ChemGrid's WHI5 gene network (20 direct
neighbors, 81 genetic edges) and the network compound-response tables.

The first 64-connection test reached 65 busy Apache workers while all six
tested apps returned 200. A larger test held 96 partial HTTP connections and
observed **99 busy workers**. Seven app/health endpoints still returned 200;
available memory stayed above 1.1 GiB in the successful repeat.

| Read-only PHP API test | Requests | HTTP 200 | p95 latency |
| --- | ---: | ---: | ---: |
| 4 concurrent | 64 | 64 | 20.5 ms |
| 8 concurrent | 64 | 64 | 35.5 ms |
| 16 concurrent | 64 | 64 | 55.5 ms |

A four-thread burst of 40 BoxPlotR homepage requests produced four 200s and
36 intentional 429s (two of the six tokens had been consumed by initial
canonical/legacy checks). No 5xx occurred. The initial harness retried both
hostnames after six seconds and correctly received a 429 on the second one;
they share a client-IP token bucket. The corrected 12-second recovery check
passed both hostnames and all other apps. This was a test timing correction,
not a production rate-limit change.

The bounded stress tests validate connection headroom and cached/light PHP
requests. They do not establish capacity for 96 simultaneous R calculations,
uncached expensive SQL queries or SONAR jobs. `stress.py` retains a 650 MiB
available-memory safety threshold and never deliberately consumes all 128
worker slots.

The additional `sustained.py` run completed 3,000 requests in 59.99 seconds at
50 requests/second, with zero skipped requests and all HTTP 200. Its p95 latency
was 15.8 ms, maximum 356 ms, and minimum available memory 1,325,656 KiB. All seven
recovery checks returned 200. This rate slightly exceeds the busiest retained
HTTP-log minute (2,776 requests/minute, about 46.3/s), but uses a known mix of
light/cached PHP endpoints and Shiny static assets. Those are different workloads
from expensive analysis jobs. Full results are saved as
`sustained-2026-11-20T003834+0000.json` in the private evidence directory.

Google Analytics peak calibration is pending authenticated access. The
connected Analytics tool returned missing Application Default Credentials; the
browser fallback requested Google sign-in. Do not describe these tests as
GA-calibrated until actual property/date/hour metrics have been retrieved.

## Preserved historical baseline

Private server storage: `/var/lib/tyerschem-availability` (mode 0700).
Local evidence copies: `.local/availability/`, excluded from Git.

- `archive/20261120-baseline/apache-logs.tar.gz`: 76 MB compressed snapshot of
  retained Apache logs, with a SHA-256 manifest. Logs were live during capture;
  tar reported that MolClass's active access log grew during reading. Treat the
  snapshot as a bounded live capture, not an atomic cross-file transaction.
- `services.jsonl`: retained Apache/Shiny journal history, reaching July 26.
- `resource-failures.jsonl`: original matching journal entries. The importer
  excludes sudo messages that merely quote diagnostic terms and counts actual
  kernel killed-process messages separately from HTTP/proxy errors.
- `availability.sqlite`: minute/status/traffic counts, operational events,
  UptimeRobot incidents, configuration timestamps, probes and capacity samples.
- `comparison.json`: regenerated before/after summary. The baseline import
  parsed 3,526,882 requests across 105 retained access-log files, from November
  5 to November 20. It does not reconstruct older discarded access logs.
- `uptimerobot-778381924-20261120.json`: 45 visible incident rows captured from
  the authenticated monitor dashboard, June 7–November 17, with incident URLs,
  UTC timestamps, displayed timestamps/durations and provenance. The native
  export action stalled, so visible rows were preserved instead.

The external monitor predates the retained server journal. The server's exact
launch date has not been proven. In the **July 26–November 19** comparison
window, the preserved monitor rows contain:

| Month/window | Incidents | Recorded downtime |
| --- | ---: | ---: |
| July 26–31 | 13 | 8 h 17 m 16 s |
| August | 5 | 2 h 39 m 9 s |
| September | 14 | 1 h 37 m 30 s |
| October | 3 | 20 m 50 s |
| November 1–19 | 3 | 59 m 24 s |
| Total | 38 | 13 h 54 m 9 s |

At capture the UptimeRobot dashboard separately reported its **Last 30 days**
summary as 99.843% uptime, four incidents and 1 h 10 m 2 s downtime; its **Last
7 days** summary was 99.562%, one incident and 44 m 7 s downtime. These are the
provider's displayed rolling-window labels, not recalculated calendar-month
statistics. Preserve both sources rather than force their boundaries to match.

## Continuing comparison

`tyerschem-availability-probe.timer` checks seven endpoints every five minutes
and stores status, response time, basic health content checks, Apache busy/idle
workers and available RAM. TLS validation remains enabled. These probes originate
on the server and cannot detect every external DNS/network/regional failure;
the existing external UptimeRobot monitor remains important and was not edited.

`tyerschem-availability-import.timer` imports access/error logs daily at 03:30 UTC,
before normal retention discards them. Imports are idempotent and preserve
earlier complete minute counts when rotated files disappear. The report splits
before/after periods at the recorded BoxPlotR and Apache changes, excludes the
mixed cutover minute, and separates validation traffic, UptimeRobot requests,
intentional 429 throttling, and 5xx errors. A partial day must not be compared
with a full day by raw counts alone.

Use at least a full week of post-change external monitoring, then compare equal
7-day and 30-day windows, outage duration/count, 5xx rate, response latency and
peak-load behavior. A short clean observation period cannot prove improved
long-term uptime. No future UptimeRobot incident data is automatically imported:
refresh its authenticated export/dashboard snapshot when comparing future
periods. No new paid monitoring plan or account settings were changed.

## Operations and rollback

Deployment scripts and raw evidence live under the private server directory.
Scripts in this repository are reviewable source, not a blind repeatable
installer: `stage_php.py` and `switch_php.py` deliberately refuse unexpected
pre-existing state. The active `mods-enabled/mpm_prefork.conf` is a regular file
on this host, different from the package's `mods-available` file.

Exact active worker-config backup:
`/var/lib/tyerschem-availability/apache-before-fpm/mpm_prefork.active.conf`.
To roll back PHP/Apache, restore that file to the active configuration, disable
`php8.5-fpm` Apache config, enable `php8.5`, validate with `apachectl configtest`,
and gracefully reload Apache. Do not stop FPM until active requests drain.
The shared Shiny and BoxPlotR services do not need restarting.

Read current data with:

```sh
sudo python3 /var/lib/tyerschem-availability/deployment/availability.py report
sudo systemctl list-timers 'tyerschem-availability-*'
```

Technical references:
[Apache FastCGI/PHP-FPM guidance](https://httpd.apache.org/docs/2.4/mod/mod_proxy_fcgi.html)
and [Apache event MPM behavior](https://httpd.apache.org/docs/2.4/mod/event.html).
