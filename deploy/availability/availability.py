#!/usr/bin/env python3
"""Private SQLite availability evidence; HTTP failures are not downtime minutes."""
import argparse, collections, concurrent.futures, datetime as dt, gzip, hashlib
import json, pathlib, re, sqlite3, subprocess, time, urllib.request, urllib.error

ROOT = pathlib.Path('/var/lib/tyerschem-availability')
UTC = dt.timezone.utc
ENDPOINTS = {
    'boxplotr': 'https://boxplotr.chemgrid.org/',
    'checkerboardr': 'https://checkerboardr.chemgrid.org/',
    'growthcurve': 'https://growthcurve.chemgrid.org/',
    'chemgrid': 'https://chemgrid.org/api/v1/health/database',
    'molclass': 'https://molclass.chemgrid.org/',
    'boxplotr-mcp': 'https://mcp.chemgrid.org/health/boxplotr',
    'boxplotr-legacy': 'https://shiny.chemgrid.org/boxplotr/',
}

def now():
    return dt.datetime.now(UTC).isoformat(timespec='seconds')

def database(root):
    root.mkdir(parents=True, exist_ok=True, mode=0o700)
    db = sqlite3.connect(root / 'availability.sqlite', timeout=60)
    db.executescript('''
    PRAGMA journal_mode=WAL;
    CREATE TABLE IF NOT EXISTS counts (
      app TEXT, minute TEXT, traffic TEXT, status INTEGER, n INTEGER,
      PRIMARY KEY(app,minute,traffic,status));
    CREATE TABLE IF NOT EXISTS events (
      fingerprint TEXT PRIMARY KEY, ts TEXT, source TEXT, kind TEXT, message TEXT);
    CREATE TABLE IF NOT EXISTS changes (ts TEXT PRIMARY KEY, label TEXT);
    CREATE TABLE IF NOT EXISTS probes (
      ts TEXT, app TEXT, status INTEGER, seconds REAL, error TEXT,
      PRIMARY KEY(ts,app));
    CREATE TABLE IF NOT EXISTS snapshots (ts TEXT, files INTEGER, lines INTEGER, first TEXT, last TEXT);
    CREATE TABLE IF NOT EXISTS capacity (ts TEXT PRIMARY KEY, busy INTEGER, idle INTEGER, available_kib INTEGER);
    CREATE TABLE IF NOT EXISTS worker_states (ts TEXT PRIMARY KEY, states_json TEXT, error TEXT);
    CREATE TABLE IF NOT EXISTS external_incidents (id TEXT PRIMARY KEY, monitor TEXT, start_utc TEXT, duration_seconds INTEGER, cause TEXT, url TEXT, captured_utc TEXT);
    ''')
    db.execute('INSERT OR IGNORE INTO changes VALUES (?,?)', ('2026-11-20T00:01:33+00:00', 'BoxPlotR isolated; pending 15s; homepage limiter'))
    db.commit()
    return db

def readlines(path):
    return gzip.open(path, 'rt', errors='replace') if str(path).endswith('.gz') else open(path, errors='replace')

def import_logs(db, logdir):
    counts = collections.Counter()
    files = lines = 0
    first = last = None
    pattern = re.compile(r'\[([^]]+)\] "[^" ]+ ([^" ]+)[^" ]*[^"\n]*" (\d{3}) ')
    for p in sorted(logdir.glob('*access.log*')):
        app = p.name.split('-access.log')[0]
        if app in ('fpm-stage', 'app-nipio-test') or app == p.name:
            continue
        files += 1
        with readlines(p) as stream:
            for line in stream:
                m = pattern.search(line)
                if not m:
                    continue
                stamp, path, status = m.groups()
                try:
                    timestamp = dt.datetime.strptime(stamp, '%d/%b/%Y:%H:%M:%S %z').astimezone(UTC)
                except ValueError:
                    continue
                minute = timestamp.replace(second=0).isoformat()
                traffic = ('validation' if re.search('deployment-validation|availability-validation|availability-probe', line, re.I)
                           else 'uptimerobot' if 'uptimerobot' in line.lower() else 'other')
                counts[(app, minute, traffic, int(status))] += 1
                first = min(first,minute) if first else minute
                last = max(last,minute) if last else minute
                lines += 1
    # Overlapping rotated files are re-scanned. MAX makes imports idempotent,
    # retains earlier complete bins when the first retained file is partial,
    # and allows the current minute to grow without double counting.
    db.executemany('''INSERT INTO counts VALUES (?,?,?,?,?) ON CONFLICT(app,minute,traffic,status)
      DO UPDATE SET n=MAX(counts.n,excluded.n)''', [(*k,v) for k,v in counts.items()])
    for p in logdir.glob('*error.log*'):
        with readlines(p) as stream:
            for line in stream:
                if not re.search('MaxRequestWorkers|AH00161|AH01102|AH01114|AH00957|AH00898', line):
                    continue
                match = re.match(r'\[([^]]+)\]', line)
                if not match:
                    continue
                try:
                    # Apache local timestamps follow America/New_York on this host.
                    from zoneinfo import ZoneInfo
                    stamp = dt.datetime.strptime(match[1], '%a %b %d %H:%M:%S.%f %Y').replace(tzinfo=ZoneInfo('America/New_York')).astimezone(UTC).isoformat()
                except ValueError:
                    continue
                kind = 'apache_worker_limit' if 'MaxRequestWorkers' in line else 'proxy_error'
                # Keep full original lines only in the root-only raw archive.
                message = re.sub(r'\[client [^]]+\]', '[client redacted]', line.strip())
                message = re.sub(r', referer:.*', '', message)
                db.execute('INSERT OR IGNORE INTO events VALUES (?,?,?,?,?)',
                           (hashlib.sha256(line.encode()).hexdigest(),stamp,p.name.split('.log')[0],kind,message))
    db.execute('INSERT INTO snapshots VALUES (?,?,?,?,?)', (now(),files,lines,first,last))
    db.commit()
    print(json.dumps({'files':files,'parsed_lines':lines,'first':first,'last':last}))

def import_journal(db, root):
    # Rebuild this source: sudo audit messages can quote diagnostic commands
    # containing 'oom' or 'MaxRequestWorkers'; those are not failure events.
    db.execute("DELETE FROM events WHERE source='journal'")
    for p in (root / 'archive').glob('*/resource-failures.jsonl'):
        for line in p.open():
            entry = json.loads(line)
            stamp = dt.datetime.fromtimestamp(int(entry['__REALTIME_TIMESTAMP'])/1e6,UTC).isoformat()
            message = entry.get('MESSAGE','')
            is_oom = entry.get('_TRANSPORT')=='kernel' and re.search(r'Killed process \d+',message)
            is_worker = entry.get('SYSLOG_IDENTIFIER')!='sudo' and entry.get('_COMM')!='sudo' and re.search(r'AH00161: server reached MaxRequestWorkers',message)
            if not (is_oom or is_worker):
                continue
            kind = 'oom_kill' if is_oom else 'apache_worker_limit'
            key = hashlib.sha256(entry.get('__CURSOR',line).encode()).hexdigest()
            db.execute('INSERT OR IGNORE INTO events VALUES (?,?,?,?,?)', (key,stamp,'journal',kind,message))
    db.commit()

def probe(db):
    stamp = now()
    def check(item):
        app,url = item
        started = time.monotonic()
        status,error = 0,''
        try:
            req = urllib.request.Request(url,headers={'User-Agent':'TyersChem-availability-probe/1.0'})
            with urllib.request.urlopen(req,timeout=15) as response:
                status=response.status
                body=response.read(2_000_000)
                if app in ('chemgrid','boxplotr-mcp'):
                    data=json.loads(body)
                    if data.get('status') not in ('ok','healthy','success'):
                        error='unexpected_health_payload'
                elif app in ('boxplotr','boxplotr-legacy') and b'BoxPlotR' not in body:
                    error='missing_app_marker'
        except urllib.error.HTTPError as exc:
            status,error=exc.code,'http_error'
        except Exception as exc:
            error=type(exc).__name__
        return stamp,app,status,round(time.monotonic()-started,4),error
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        results=list(pool.map(check,ENDPOINTS.items()))
    db.executemany('INSERT OR REPLACE INTO probes VALUES (?,?,?,?,?)',results)
    try:
        with urllib.request.urlopen('http://127.0.0.1/server-status?auto',timeout=5) as response:
            state=response.read().decode()
            fields=dict(re.findall(r'^(BusyWorkers|IdleWorkers): (\d+)$',state,re.M))
        scoreboard=re.search(r'^Scoreboard: (\S+)$',state,re.M)
        if not scoreboard:
            raise ValueError('missing_scoreboard')
        # Aggregate states only: never persist visitor IPs or request URLs.
        states=dict(collections.Counter(scoreboard[1]))
        mem=re.search(r'MemAvailable:\s+(\d+)',pathlib.Path('/proc/meminfo').read_text())
        db.execute('INSERT OR REPLACE INTO capacity VALUES (?,?,?,?)',(stamp,int(fields['BusyWorkers']),int(fields['IdleWorkers']),int(mem[1])))
        db.execute('INSERT OR REPLACE INTO worker_states VALUES (?,?,?)',(stamp,json.dumps(states,sort_keys=True),''))
    except Exception as exc:
        db.execute('INSERT OR REPLACE INTO worker_states VALUES (?,?,?)',(stamp,'{}',type(exc).__name__))
    db.commit()
    print(json.dumps(results))

def report(db, root):
    for path in root.glob('uptimerobot-*.json'):
        external=json.loads(path.read_text())
        for row in external['incidents']:
            db.execute('INSERT OR REPLACE INTO external_incidents VALUES (?,?,?,?,?,?,?)',
                       (row['id'],external['monitor_id'],row['start_utc'],row['duration_seconds'],row['cause'],row['url'],external['captured_utc']))
    db.commit()
    changes=list(db.execute('SELECT ts,label FROM changes ORDER BY ts'))
    buckets=[]
    boundaries=[('', 'before recorded changes')]+changes
    for i,(start,label) in enumerate(boundaries):
        end=boundaries[i+1][0] if i+1<len(boundaries) else '9999'
        # Omit the minute containing a change; it mixes old and new settings.
        lower=start[:16]+':59+00:00' if start else ''
        upper=end[:16]+':00+00:00' if end!='9999' else end
        rows=list(db.execute('''SELECT app,traffic,SUM(n),SUM(CASE WHEN status>=500 THEN n ELSE 0 END),
          SUM(CASE WHEN status=429 THEN n ELSE 0 END),MIN(minute),MAX(minute)
          FROM counts WHERE minute>? AND minute<? GROUP BY app,traffic''',(lower,upper)))
        buckets.append({'label':label,'start':start,'end':end,'counts':[dict(zip(['app','traffic','requests','http_5xx','http_429','first','last'],r)) for r in rows]})
    output={'generated_utc':now(),'caveats':[
        'HTTP error rate is not time-based uptime. Client timeouts may never reach access logs.',
        'Retained access logs cover about two weeks; journal/error history is sparse and longer.',
        'Validation traffic is separate. 429 is throttling, not pooled with 5xx.',
        'Short post-change exposure is insufficient to establish a long-term improvement.',
        'Server-origin probes cannot detect all external DNS, network or regional outages.'
    ],'changes':changes,'periods':buckets,
    'events':list(db.execute('SELECT ts,source,kind,message FROM events ORDER BY ts')),
    'external_incidents':list(db.execute('SELECT * FROM external_incidents ORDER BY start_utc')),
    'probe_summary':list(db.execute('''SELECT app,COUNT(*),SUM(CASE WHEN status=200 AND error='' THEN 0 ELSE 1 END),MIN(ts),MAX(ts),MAX(seconds) FROM probes GROUP BY app'''))}
    (root/'comparison.json').write_text(json.dumps(output,indent=2))
    print(json.dumps({'report':str(root/'comparison.json'),'changes':changes,'events':len(output['events']),'probe_summary':output['probe_summary']}))

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('command',choices=['import','probe','report','mark'])
    parser.add_argument('--root',type=pathlib.Path,default=ROOT)
    parser.add_argument('--logs',type=pathlib.Path,default=pathlib.Path('/var/log/apache2'))
    parser.add_argument('--label')
    args=parser.parse_args()
    db=database(args.root)
    if args.command=='import':
        import_logs(db,args.logs);import_journal(db,args.root);report(db,args.root)
    elif args.command=='probe':
        probe(db);report(db,args.root)
    elif args.command=='mark':
        if not args.label: parser.error('--label required')
        db.execute('INSERT INTO changes VALUES (?,?)',(now(),args.label));db.commit()
    else:report(db,args.root)
