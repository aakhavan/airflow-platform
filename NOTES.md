# NOTES

## Current state
Z1 is in place. terraform/modules/data-landing-zone-azure creates the resource group, ADLS Gen2 lake (HNS on, shared keys off), RBAC Key Vault, and user-assigned identity with the two data-plane roles; terraform/envs/azure-dlz calls the module with Entra storage auth and no backend. Mock-provider tests, pytest, and accept_z1 passed. Databricks is not created yet. No Azure apply has been run.

## Open questions
- S1 verify (auth manager): the official 3.3.2 compose file uses the **FAB auth manager** (`airflow.providers.fab.auth_manager.fab_auth_manager.FabAuthManager`), not Simple as spec §4 assumed. Its documented local admin login is `_AIRFLOW_WWW_USER_USERNAME` / `_AIRFLOW_WWW_USER_PASSWORD` = airflow / airflow, created by airflow-init. We kept FAB.
- S1 image size: airflow-platform:local is 3.23 GB, above the 2.5 GB line. All five providers (docker, standard, git, amazon, google) and fab are already preinstalled in `apache/airflow:3.3.2-python3.12` at the constrained versions, and our layer adds about 5 MB. A `CLOUD_PROVIDERS` switch would not shrink anything, so none was added. Only a `-slim` base would, and the spec doesn't allow one.
- S1: Airflow 3.4.0 is already on PyPI. The plan pins 3.3.x, so we use 3.3.2, the latest 3.3 patch.
- **S2 blocker (isolation check, needs a human decision):** `pandas` 3.0.5 is in `airflow-platform:local`. It comes from the official base image `apache/airflow:3.3.2-python3.12`, where `pip show pandas` gives "Required-by: apache-airflow-providers-google, apache-airflow-providers-snowflake, db-dtypes, pandas-gbq". It is a hard dependency of the google provider that spec §3 requires, so spec §3 (google provider) and the §5 denylist (pandas) contradict each other. The other five denylist names are absent. The options all touch `image/` or `plan/`, which S2 may not edit: (a) drop `apache-airflow-providers-google` and uninstall the preinstalled google/snowflake providers plus pandas in `image/Dockerfile`; (b) take pandas off the denylist as "allowed when a provider pulls it in"; (c) build on a slim base with no google provider.
- **S2 (acceptance probe):** `docker run --entrypoint pip airflow-platform:local list` exits 126 with "bash: /root/bin/pip: Permission denied". The stock base image does the same: its PATH starts with `/root/bin`, which holds a root-only pip guard script, and `/root` is mode 700 for user 50000. `--entrypoint /home/airflow/.local/bin/pip` works. The fix would be an `image/` change, e.g. `ENV PATH=/home/airflow/.local/bin:/usr/python/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`. That is outside S2's paths, so it is not made.
- S2 verify (token route): the core `/openapi.json` has only `/api/v2/auth/login|logout`. The FAB auth manager serves its own app under `/auth` (`/auth/openapi.json`), where `POST /auth/token` takes `{"username","password"}` and returns 201 `{"access_token"}`. There is also `POST /auth/token/cli`. The spec's route holds with FAB.
- S2 verify (proxy sections): `CONTAINERS=1 IMAGES=1 POST=1` (plus the image's default `PING`/`VERSION`) is enough for DockerOperator with `force_pull=False`, `mount_tmp_dir=False` and `auto_remove="success"`. Nothing else was needed. IMAGES is needed because the operator lists images before deciding to pull.
- S3 verify (DAG bundles): WebFetch of the 3.3 docs was denied in this session, and no Airflow source is on the host, so the facts below come from the Airflow 3.x "DAG bundles" docs as known and were **confirmed on the running 3.3.2 stack**. `GET /api/v2/dags` shows `hello_workload` with `bundle_name: examples`, and import_errors is 0. Config: `[dag_processor] dag_bundle_config_list` (env `AIRFLOW__DAG_PROCESSOR__DAG_BUNDLE_CONFIG_LIST`), a JSON list of `{"name","classpath","kwargs"}`; the default is one `dags-folder` LocalDagBundle, which our list replaces. `LocalDagBundle` = `airflow.dag_processing.bundles.local.LocalDagBundle`, kwargs `path` (+ base `refresh_interval`). `GitDagBundle` = `airflow.providers.git.bundles.git.GitDagBundle` (git provider), kwargs `tracking_ref` (required), `subdir`, `git_conn_id`, `repo_url`, `refresh_interval`. Unit-tested only, never run live. Readers: the dag-processor parses; the scheduler runs tasks with LocalExecutor (workers need the bundle); the triggerer; and the api-server instantiates bundles for view URLs. All four get the env var and the read-only mounts. The git kwargs were not checked against the provider source.
- S3 verify (multiple env files): `docker compose --env-file stack/.env --env-file stack/.env.generated` reads both, a later file winning on duplicates (Compose v2). This was confirmed live: the override's `${AIRFLOW__DAG_PROCESSOR__DAG_BUNDLE_CONFIG_LIST:?...}` guard would abort compose if the second file were ignored, and up succeeded with the examples bundle loaded.
- S4 verify (plugins): WebFetch of the 3.3 "Plugins" / "Custom view plugin" docs was denied again, so these facts come from the **running 3.3.2 server's `/openapi.json`** and the live plugin. Plugins route: `GET /api/v2/plugins` (`limit`, `offset`; also `/api/v2/plugins/importErrors`). `external_views` keys (`ExternalViewResponse`): `name` and `href` (required), `icon`, `icon_dark_mode`, `url_route`, `category`, `nav_top_level` (default false), and `destination`, which is one of `nav|dag|dag_run|task|task_instance|base` (default `nav`). The schema has **no key that limits a `dag` tab to some DAGs** (by id prefix or tag), so the tab shows on every DAG, as spec §7 allows. Extra-links route: `GET /api/v2/dags/{dag_id}/dagRuns/{run_id}/taskInstances/{task_id}/links` (`map_index`, `try_number`) returns `{"extra_links": {name: url}}`, so `stack links` uses `"source": "api"` and the computed fallback isn't needed. `get_link(self, operator, *, ti_key)` with `BaseOperatorLink` from `airflow.sdk` works live: the run's link came back from the API. The signature wasn't checked against the docs text. Airflow loads `plugins/project_views/__init__.py` as module `__init__` (source `$PLUGINS_FOLDER/project_views/__init__.py`), so relative imports would break, and the views logic is copied in. `AIRFLOW__CORE__LAZY_LOAD_PLUGINS` is not set: the views and the link work with the default, and the docs couldn't be read to show it's needed.

## Relocks
- 21 Dec 2026 16:22: first lock of plan-azure.yaml (Z1-Z3, spec 14, committed d0eba3d); the lock file still held the S0-S10 plan.yaml lock, so nothing in the Azure plan was locked yet. (via supervise, by Claude via chat (delegated by Amir)) (changed: plan-azure.yaml, plan.yaml, plan/accept/_tf.py, plan/accept/accept_z1.py, plan/accept/accept_z2.py, plan/accept/accept_z3.py, plan/prompts/S0.md, plan/prompts/S1.md, plan/prompts/S10.md, plan/prompts/S2.md, plan/prompts/S3.md, plan/prompts/S4.md, plan/prompts/S5.md, plan/prompts/S6.md, plan/prompts/S7.md, plan/prompts/S8.md, plan/prompts/S9.md, plan/prompts/Z1.md, plan/prompts/Z2.md, plan/prompts/Z3.md)

## Open questions
- Volume name: the worktree compose file has no `name:`, so started from `../governor-airflow` its volume is probably `governor-airflow_governor-data`, not the DAG default `governor_governor-data` (which `.env.example` also sets). I could not check: `docker volume ls` was denied. If they differ, the task writes to a fresh empty volume and the API never sees the profile. The acceptance picks the first volume that ends in `governor-data`. Fix after checking: set `AIRFLOW_VAR_GOVERNOR_DATA_VOLUME` in `stack/.env` (or start governor with `-p governor`).
  - Resolved 13 Nov (fix loop): it was `governor-airflow_governor-data` (the acceptance found it; the run had written to `governor_governor-data`). `.env.example`, the test allowlist and the runbook now use the worktree name, and their comments say it goes back to `governor_governor-data` after the merge (S6+). `stack/.env` was the unedited example apart from the quotes (compared by script, never printed), so I deleted it and `up` recreated it. `accept_s5` passes.

- 13 Nov 20:47 (Claude via chat): S5 secret-scan false positives on documented test-bed defaults in stack/.env.example; quoted the AIRFLOW_VAR_ values (valid compose env syntax). Resume waits for A1 approval + governor stack up.

- 13 Nov 21:07 (Claude via chat): S10 prompt gains a short "Configuration and secrets" README section (Amir asked). Needs relock.

- 13 Nov 21:45 (Claude via chat): S5 verdict_stop fixed by hand: new {run_id_safe} placeholder (validator, views, plugin copy, test), governor link uses it, runbook gets --dsn and the worktree .env step, accept_s5 checks the link carries the file stem. relock_resume.

## Z1 result (implement-2)
Azure data landing zone module (`terraform/modules/data-landing-zone-azure`), env `terraform/envs/azure-dlz`, mock-provider tests, `stack/versions.yaml` azurerm 4.81.0, pytest DLZ checks, and `.gitignore` terraform carry-over. Storage and Key Vault names use `random_string` (6 chars) with `name_prefix` and `environment`. `uv run python plan/accept/accept_z1.py` passes with local Terraform 1.13.4.

## Open questions (Z1)
- Z1 verify: Key Vault RBAC flag on azurerm 4.81.0 is `rbac_authorization_enabled` (not `enable_rbac_authorization`); validate succeeded against the locked provider.
- Z1 verify: Databricks availability in `germanywestcentral`, `no_public_ip` without VNet injection, and whether mock_provider needs a `features {}` stub were not checked against Azure or live docs in this loop.

## Additions for the next plan
S10 is the last factory step (HUMAN release). A clone without governor-airflow beside it should start with pwsh scripts/up.ps1 -Projects projects/ci.yaml; projects/projects.yaml points at ../../governor-airflow and projects.py rejects a missing path. No logs/smoke-*.json exists, so the README says real cloud smoke has not been run. checkov and the Mermaid diagrams have not executed; the first CI run and GitHub's renderer are the check. Carry-over: .gitignore has no terraform.tfvars, backend.tf, or *.tfplan rule, so a local copy fails test_no_tfvars_committed and test_no_backend_block_in_envs. Scripts need PowerShell 7.2+.

## Z1 result
*Azure data landing zone part 1 (lake, vault, identity, env) with mock-provider tests, 21 Dec 2026 18:05.*

Implementer `cursor-composer`; reviewers `cursor-grok-medium-fast`: pass; 4 fix loop(s); branch `factory/Z1`.

| check | ok | detail |
|---|---|---|
| module main.tf exists | yes |  |
| azurerm pinned to 4.x | yes |  |
| lake is ADLS Gen2 (HNS on) | yes |  |
| shared keys off | yes |  |
| no public blobs | yes |  |
| TLS 1.2 | yes |  |
| containers from a variable | yes |  |
| key vault uses RBAC | yes |  |
| no key vault access policies | yes |  |
| Terraform holds no secret values | yes |  |
| user-assigned identity | yes |  |
| data-plane roles | yes |  |
| no subscription-scope roles | yes |  |
| no Databricks yet (Z2) | yes |  |
| outputs carry no keys | yes |  |
| outputs present | yes |  |
| mock provider tests | yes |  |
| env configures azurerm with Entra storage auth | yes |  |
| env has no backend block | yes |  |
| example tfvars only | yes |  |
| azurerm recorded in versions.yaml | yes |  |
| no secrets in repo files | yes |  |
| terraform fmt | yes |  |
| init terraform/modules/data-landing-zone-azure | yes | If you ever set or change modules or backend configuration for Terraform, | rerun this command to reinitialize your work |
| validate terraform/modules/data-landing-zone-azure | yes | Success! The configuration is valid. |
| init terraform/envs/azure-dlz | yes | If you ever set or change modules or backend configuration for Terraform, | rerun this command to reinitialize your work |
| validate terraform/envs/azure-dlz | yes | Success! The configuration is valid. |
| terraform test terraform/modules/data-landing-zone-azure | yes | tests/main.tftest.hcl... pass |  | Success! 7 passed, 0 failed. |
| terraform/modules/data-landing-zone-azure has a test file | yes |  |
| pytest tests | yes | 99 passed in 0.81s |
| required tests present | yes | 4 found |

Review: Z1 matches spec §14: ADLS Gen2 with HNS and shared keys off, RBAC-only Key Vault, user-assigned identity with Storage Blob Data Contributor and Key Vault Secrets User at resource scope, Entra-auth env, and mock-provider tests. accept_z1 passed, including validate against azurerm 4.81.0. Outputs carry no keys or SAS.

For Amir: Databricks availability in germanywestcentral and no_public_ip without VNet injection are still unverified and belong to Z2. This review did not re-run terraform; it relied on the recorded accept_z1 pass against locked azurerm 4.81.0.

## Additions for Z2
Z2 adds count-guarded azurerm_databricks_access_connector (SystemAssigned) and azurerm_databricks_workspace sku=premium, both gated by enable_databricks (already a module/env input, default true). Connector gets Storage Blob Data Contributor on the lake; set custom_parameters.no_public_ip = true and an explicit managed resource group name. Leave a locals comment in main.tf marks the insertion point. Tests must cover enable_databricks false (no workspace/connector) and true (premium + connector storage role). Verify Databricks in germanywestcentral and whether no_public_ip needs VNet injection. mock_provider azurerm tests already passed with override_data UUIDs and no features {} stub. Keep azurerm ~> 4.81 / locked 4.81.0, storage_use_azuread = true, and Key Vault flag rbac_authorization_enabled. Storage and vault names use random_string. Unity Catalog, private endpoints, and diagnostics stay out of scope.
