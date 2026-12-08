# Monitoring requirements: 06-markdown-notes

- Language(s): python, ruby  (primary: Ruby)
- Framework(s): unknown
- Database(s): postgresql
- Listen port hints: 8006, 8000, 8080
- Scrape path: `/metrics`  ·  expected metric contract: `umb`

## 1. Platform (once per machine)

- [ ] **Docker Engine + Compose v2**: runs Prometheus, Grafana and database exporters (`docker compose version`)
- [ ] **Python 3.9+**: runs monitoring_cli.py (`python --version`)
- [ ] **PyYAML**: reads/writes compose + Prometheus YAML (`pip install -r requirements.txt`)
- [ ] **Free host ports 9090 (Prometheus) and 3000 (Grafana)**: the stack binds both to 127.0.0.1 (`docker compose ps`)
- [ ] **GRAFANA_ADMIN_PASSWORD in .env**: otherwise the default placeholder password is used (`copy .env.example to .env`)

## 2. Application instrumentation

Automatic injection: **MANUAL**: no automatic injector for this stack: copy the generated template from .monitoring/instrumentation/templates/ and expose /metrics.

> Several languages were detected. One project registers ONE scrape target: run `monitoring_cli.py project apply <subfolder> --auto --inject` for every service folder.

| Ecosystem | Package | Required | Install | Why |
|---|---|---|---|---|
| gem | `prometheus-client` | yes | `bundle add prometheus-client` | manual integration (see template) |

After injection, **rebuild/restart the application** (`docker compose up -d --build` for containers).

## 3. Databases

| Engine | Exporter image | Target | Up metric |
|---|---|---|---|
| PostgreSQL | `quay.io/prometheuscommunity/postgres-exporter:v0.15.0` | `umb-06-markdown-notes-postgres-exporter:9187` | `pg_up` |

Fill in connection details: copy `prometheus/exporters/06-markdown-notes.env.example` to `prometheus/exporters/06-markdown-notes.env`, then run the `docker compose ... up -d` command printed at the top of the generated exporter compose file.

## 4. Prometheus and Grafana (generated automatically by `project apply`)

- File-SD target: `prometheus/targets/06-markdown-notes.json` (job `file-sd-native`)
- Alert rules: `prometheus/projects/rules/06-markdown-notes.yml`
- Grafana datasource: uid `prometheus` -> `http://prometheus:9090` (provisioned by `grafana/provisioning/datasources/datasource.yml`)
- Dashboard: uid `umb-06-markdown-notes` (grafana/provisioning/dashboards/06-markdown-notes-umb.dashboard.json)

## 5. Verify

`python monitoring_cli.py project check "<project path>" --traffic 20`
