# Runbook: Hallmark as a project

[Hallmark](https://github.com/aakhavan/hallmark) is the first external project wired into this
platform. Its DAG `governor_profile_raw` profiles the `raw` schema of Hallmark's Postgres test bed. The task is a
`DockerOperator` that starts the local `hallmark:local` image through the platform's Docker socket proxy. The Airflow
image gets no Hallmark code ([ADR 0001](../adr/0001-thin-orchestrator.md)). The profile lands on Hallmark's data
volume (`governor_governor-data`) as `/data/profiles/<run id with ':' as '_'>.json`. Hallmark's API serves it at
`GET /profiles/{run_id}`, and the Streamlit page **Profiles** shows it.

Hallmark kept the `governor_` names in its DAG, variables, and data volume, so those names are still valid here.

| piece | where | port |
|---|---|---|
| test bed Postgres (`shop`, schema `raw`) | `../hallmark` (see Hallmark's README) | 55432 |
| Hallmark API / Streamlit UI | `../hallmark` (see Hallmark's README) | 8000 / 8501 |
| Airflow (this repo) | `stack/` | 8080 |

## Start-up order

Run these steps in order: Airflow needs the `hallmark:local` image and the `governor_governor-data` volume, and the
DAG needs Hallmark's test bed database.

1. **Clone Hallmark next to this repo.** Put the checkout at `../hallmark` so `projects/hallmark.yaml` finds
   `../../hallmark/airflow/dags`:
   ```powershell
   git clone https://github.com/aakhavan/hallmark.git ../hallmark
   ```
2. **Start Hallmark's test bed and stack.** Follow the instructions in
   [Hallmark's README](https://github.com/aakhavan/hallmark#readme) to start the Postgres test bed, load the data and
   roles, build the `hallmark:local` image, and start Hallmark's API (`http://localhost:8000`) and Streamlit UI
   (`http://localhost:8501`). Starting Hallmark's stack creates the `governor_governor-data` volume.
3. **Add the variables to `stack/.env`.** If `stack/.env` does not exist yet, copy `stack/.env.example` to
   `stack/.env`. Make sure `stack/.env` includes these seven lines (`AIRFLOW_VAR_DOCKER_URL` is already in
   `stack/.env.example`; the six `AIRFLOW_VAR_GOVERNOR_*` lines match Hallmark's local test bed defaults):
   ```dotenv
   AIRFLOW_VAR_DOCKER_URL="tcp://docker-proxy:2375"
   AIRFLOW_VAR_GOVERNOR_DATA_VOLUME="governor_governor-data"
   AIRFLOW_VAR_GOVERNOR_PG_HOST="host.docker.internal"
   AIRFLOW_VAR_GOVERNOR_PG_PORT="55432"
   AIRFLOW_VAR_GOVERNOR_PG_DB="shop"
   AIRFLOW_VAR_GOVERNOR_BUILD_USER="governor_build"
   AIRFLOW_VAR_GOVERNOR_BUILD_PASSWORD="governor_build_local"
   ```
   Airflow reads `AIRFLOW_VAR_<NAME>` environment variables before the metastore. They do not appear in the UI's
   Variables list, and a Variable with the same name set in the UI has no effect. To change a value, edit `stack/.env`
   and run `up.ps1` again.
4. **Start Airflow with the Hallmark registry.** From the root of this repo:
   ```powershell
   pwsh scripts/up.ps1 -Projects projects/hallmark.yaml
   ```
   This renders the `hallmark` DAG bundle and its read-only mount. Confirm that the DAG loaded:
   ```powershell
   uv run python -m airflow_platform.stack status --dags
   ```
   `governor_profile_raw` should appear in the list.

## Variables

| Variable | local default | used for |
|---|---|---|
| `docker_url` | `tcp://docker-proxy:2375` | the Docker API, through the proxy |
| `governor_data_volume` | `governor_governor-data` | Hallmark's data volume mounted at `/data` |
| `governor_pg_host` / `_port` / `_db` | `host.docker.internal` / `55432` / `shop` | the test bed Postgres |
| `governor_build_user` / `_password` | `governor_build` / `governor_build_local` | the test bed build login |

## Trigger the DAG

- **UI:** open `http://localhost:8080`, log in as `airflow`/`airflow`, open **governor_profile_raw**, then click
  **Trigger**. The DAG is manual only.
- **CLI:**
  ```powershell
  uv run python -m airflow_platform.stack trigger governor_profile_raw     # prints the run_id
  uv run python -m airflow_platform.stack wait governor_profile_raw <run_id>
  uv run python -m airflow_platform.stack logs governor_profile_raw <run_id> profile
  ```

## Open the report

- **Task link:** open the run, select the `profile` task, and click the **Open report** extra link. It points to
  `http://localhost:8501/Profiles?run_id=<run id>` (with `:` replaced by `_`, URL-quoted). The Profiles page reads
  `run_id` from the query string and asks the API for that profile. Paste your Hallmark API token in the UI if it
  asks. The link exists only on DAGs whose id starts with `governor_`.
  CLI: `uv run python -m airflow_platform.stack links governor_profile_raw <run_id> profile`.
- **Hallmark view:** **Browse → Hallmark** in the Airflow nav, or the **Hallmark** tab on a DAG page, opens the
  Streamlit UI inside Airflow. In Airflow 3.3 the tab shows on every DAG.

## Troubleshooting

- **Volume name.** Hallmark's data volume is always called `governor_governor-data`. Check with
  `docker volume ls --filter name=governor_governor-data` and verify `AIRFLOW_VAR_GOVERNOR_DATA_VOLUME` in `stack/.env`
  matches. A wrong name is not an error: Docker quietly creates a new empty volume, so the task succeeds, but the API
  and UI never see the profile (`404` on `/profiles/{run_id}`).
- **`host.docker.internal`.** The task container reaches the test bed through the host's published port `55432`. The
  DAG adds `extra_hosts: host.docker.internal:host-gateway`, so this also works on Linux. A connection refused error
  means the test bed is down or uses a different port, so set `AIRFLOW_VAR_GOVERNOR_PG_PORT`. An auth error means the
  test bed roles are not applied yet or the password differs.
- **Proxy sections.** The DAG goes through `docker-proxy` (`tecnativa/docker-socket-proxy`), which allows only
  `CONTAINERS`, `IMAGES` and `POST`. A `403` from the proxy means the call needs a section that is off. Turn it on in
  `stack/compose.yaml` only if a workload really needs it, and never turn on `EXEC`, `VOLUMES` or `SYSTEM`.
  `hallmark:local` is a local image, so if it is missing the pull fails—build it first in the Hallmark repo.
- **DAG missing.** `uv run python -m airflow_platform.stack status --dags` shows the bundles. Check that
  `../hallmark/airflow/dags` exists on the host and that you ran `scripts/up.ps1 -Projects projects/hallmark.yaml`
  after changing the registry.
- **Report page empty.** The Profiles page lists stored profiles when `run_id` is unknown. Check the API with
  `curl -H "Authorization: Bearer <token>" http://localhost:8000/profiles`.
