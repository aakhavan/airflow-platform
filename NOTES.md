# NOTES

## Current state
P1 adds Conftest/Rego policies DLZ-001–008 under policy/azure/ with unit tests and bad fixtures, pins openpolicyagent/conftest:v0.71.1, and extends docs/azure-dlz.md with Policy checks plus the Z3 learning-page fixes. README links the policy section. The Azure module passes every policy offline. No Azure apply has been run.

## Open questions
- **P1 (conftest hcl2 parse, `logs/p1-parse.json`):** `resource.<type>.<name>` is a one-element list of attribute maps; nested blocks (`identity`, `blob_properties`, `access_policy`) are lists of objects. Boolean and numeric literals stay JSON booleans/numbers; interpolations become `"${...}"` strings. `count` / `for_each` appear as expression strings on that same map (policies see the guarded resources regardless).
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
- 22 Dec 2026 22:10: first lock of plan-policy.yaml (P1, spec 15, committed bf51102); factory lock refused because the repo still held the Azure plan lock (via supervise, by Claude via chat (delegated by Amir)) (changed: plan-azure.yaml, plan-policy.yaml, plan/accept/accept_p1.py, plan/prompts/P1.md, plan/prompts/Z1.md, plan/prompts/Z2.md, plan/prompts/Z3.md)

## Open questions
- Volume name: the worktree compose file has no `name:`, so started from `../governor-airflow` its volume is probably `governor-airflow_governor-data`, not the DAG default `governor_governor-data` (which `.env.example` also sets). I could not check: `docker volume ls` was denied. If they differ, the task writes to a fresh empty volume and the API never sees the profile. The acceptance picks the first volume that ends in `governor-data`. Fix after checking: set `AIRFLOW_VAR_GOVERNOR_DATA_VOLUME` in `stack/.env` (or start governor with `-p governor`).
  - Resolved 13 Nov (fix loop): it was `governor-airflow_governor-data` (the acceptance found it; the run had written to `governor_governor-data`). `.env.example`, the test allowlist and the runbook now use the worktree name, and their comments say it goes back to `governor_governor-data` after the merge (S6+). `stack/.env` was the unedited example apart from the quotes (compared by script, never printed), so I deleted it and `up` recreated it. `accept_s5` passes.

- 13 Nov 20:47 (Claude via chat): S5 secret-scan false positives on documented test-bed defaults in stack/.env.example; quoted the AIRFLOW_VAR_ values (valid compose env syntax). Resume waits for A1 approval + governor stack up.

- 13 Nov 21:07 (Claude via chat): S10 prompt gains a short "Configuration and secrets" README section (Amir asked). Needs relock.

- 13 Nov 21:45 (Claude via chat): S5 verdict_stop fixed by hand: new {run_id_safe} placeholder (validator, views, plugin copy, test), governor link uses it, runbook gets --dsn and the worktree .env step, accept_s5 checks the link carries the file stem. relock_resume.

## Z2 result
*Databricks workspace and access connector with mock-provider tests, 21 Dec 2026 19:01.*

Implementer `cursor-composer`; reviewers `cursor-grok-medium-fast`: pass; 1 fix loop(s); branch `factory/Z2`.

| check | ok | detail |
|---|---|---|
| workspace present | yes |  |
| workspace is premium | yes |  |
| access connector present | yes |  |
| both guarded by enable_databricks | yes |  |
| no public IP for clusters | yes |  |
| managed resource group named | yes |  |
| connector reaches the lake | yes |  |
| Databricks outputs | yes |  |
| still no secret values | yes |  |
| env passes enable_databricks | yes |  |
| no secrets in repo files | yes |  |
| terraform fmt | yes |  |
| init terraform/modules/data-landing-zone-azure | yes | If you ever set or change modules or backend configuration for Terraform, | rerun this command to reinitialize your work |
| validate terraform/modules/data-landing-zone-azure | yes | Success! The configuration is valid. |
| init terraform/envs/azure-dlz | yes | If you ever set or change modules or backend configuration for Terraform, | rerun this command to reinitialize your work |
| validate terraform/envs/azure-dlz | yes | Success! The configuration is valid. |
| terraform test terraform/modules/data-landing-zone-azure | yes | tests/main.tftest.hcl... pass |  | Success! 9 passed, 0 failed. |
| terraform/modules/data-landing-zone-azure has a test file | yes |  |
| terraform fmt | yes |  |
| init terraform/modules/airflow-vm-aws | yes | If you ever set or change modules or backend configuration for Terraform, | rerun this command to reinitialize your work |
| validate terraform/modules/airflow-vm-aws | yes | Success! The configuration is valid. |
| init terraform/envs/aws | yes | If you ever set or change modules or backend configuration for Terraform, | rerun this command to reinitialize your work |
| validate terraform/envs/aws | yes | Success! The configuration is valid. |
| terraform test terraform/modules/airflow-vm-aws | yes | tests/main.tftest.hcl... pass |  | Success! 3 passed, 0 failed. |
| terraform/modules/airflow-vm-aws has a test file | yes |  |
| terraform fmt | yes |  |
| init terraform/modules/airflow-vm-gcp | yes | If you ever set or change modules or backend configuration for Terraform, | rerun this command to reinitialize your work |
| validate terraform/modules/airflow-vm-gcp | yes | Success! The configuration is valid. |
| init terraform/envs/gcp | yes | If you ever set or change modules or backend configuration for Terraform, | rerun this command to reinitialize your work |
| validate terraform/envs/gcp | yes | Success! The configuration is valid. |
| terraform test terraform/modules/airflow-vm-gcp | yes | tests/main.tftest.hcl... pass |  | Success! 4 passed, 0 failed. |
| terraform/modules/airflow-vm-gcp has a test file | yes |  |
| pytest tests | yes | 101 passed in 0.76s |
| required tests present | yes | 4 found |

Review: Z2 adds a premium Databricks workspace and SystemAssigned access connector, both count-guarded by enable_databricks, with Storage Blob Data Contributor on the connector identity. Outputs are null when disabled. Mock tests cover default and disabled cases, including null outputs. NOTES records that azurerm 4.81.0 accepted no_public_ip without VNet fields offline, and that germanywestcentral was not checked live. AWS and GCP are not in the step diff. accept_z2 passed.

For Amir: No live Azure apply. Databricks in germanywestcentral is still unverified. Provider 4.81.0 accepted no_public_ip without VNet injection fields in validate/test only.

## Additions for Z3
Z3 writes the learning page, README section, and first-apply runbook. When enable_databricks is true (default), the module creates azurerm_databricks_workspace.dlz (sku premium, no_public_ip true, managed RG rg-<prefix>-<env>-dbx-mrg) and azurerm_databricks_access_connector.lake (SystemAssigned) with Storage Blob Data Contributor on the lake. Outputs databricks_workspace_url, databricks_workspace_id, and access_connector_id are null when enable_databricks is false. Env azure-dlz already passed enable_databricks and now re-exports those outputs. Unity Catalog metastore, storage credential, external locations, private endpoints, and diagnostics remain out of scope and need the databricks provider. No Azure apply was run. NOTES Open questions (Z2): locked azurerm 4.81.0 validate/test accepted no_public_ip without VNet injection fields; live apply and Databricks availability in germanywestcentral were not checked. Keep testing offline with mock_provider.

## Additions for the next plan
Next step can assume policy/azure holds package main rules DLZ-001–008, fixtures bad_001.tf–bad_008.tf, conftest image openpolicyagent/conftest:v0.71.1 in stack/versions.yaml, and docs/azure-dlz.md Policy checks. Policies parse hcl2 source: resource.<type>.<name> is a one-element list; literals stay JSON types; interpolations are "${...}". DLZ-006 treats /subscriptions/ without /resourceGroups/ and /providers/Microsoft.Management/ as bad literals. CI does not yet run Conftest; acceptance is plan/accept/accept_p1.py. terraform/ was not changed.

## P1 result
*Conftest policies DLZ-001..008 with Rego tests and bad fixtures; learning-page fixes, 22 Dec 2026 22:16.*

Implementer `cursor-composer`; reviewers `cursor-grok-medium-fast`: pass; 0 fix loop(s); branch `factory/P1`.

| check | ok | detail |
|---|---|---|
| policy files present | yes | policy/azure |
| rego unit tests present | yes |  |
| all rule IDs DLZ-001..008 in deny messages | yes | missing: [] |
| deny rules | yes |  |
| conftest image pinned (not latest) | yes | openpolicyagent/conftest:v0.71.1 |
| conftest can parse the module | yes |     } |   } | } |
| conftest verify (Rego unit tests) pass | yes | 16 passed; 16 tests, 16 passed, 0 warnings, 0 failures, 0 exceptions, 0 skipped |
| real module passes every policy | yes | 32 tests, 32 passed, 0 warnings, 0 failures, 0 exceptions |
| fixture bad_001.tf exists | yes |  |
| bad_001.tf is denied by DLZ-001 | yes | FAIL - policy/azure/fixtures/bad_001.tf - main - DLZ-001: storage account bad must set shared_access_key_enabled = false |
| fixture bad_002.tf exists | yes |  |
| bad_002.tf is denied by DLZ-002 | yes | FAIL - policy/azure/fixtures/bad_002.tf - main - DLZ-002: storage account bad must set is_hns_enabled = true |  | 8 test |
| fixture bad_003.tf exists | yes |  |
| bad_003.tf is denied by DLZ-003 | yes | FAIL - policy/azure/fixtures/bad_003.tf - main - DLZ-003: storage account bad must set min_tls_version = "TLS1_2" and al |
| fixture bad_004.tf exists | yes |  |
| bad_004.tf is denied by DLZ-004 | yes | FAIL - policy/azure/fixtures/bad_004.tf - main - DLZ-004: key vault bad must use RBAC (rbac_authorization_enabled = true |
| fixture bad_005.tf exists | yes |  |
| bad_005.tf is denied by DLZ-005 | yes | FAIL - policy/azure/fixtures/bad_005.tf - main - DLZ-005: Terraform must not declare azurerm_key_vault_secret resources  |
| fixture bad_006.tf exists | yes |  |
| bad_006.tf is denied by DLZ-006 | yes | FAIL - policy/azure/fixtures/bad_006.tf - main - DLZ-006: role assignment bad must not use a subscription or management- |
| fixture bad_007.tf exists | yes |  |
| bad_007.tf is denied by DLZ-007 | yes | FAIL - policy/azure/fixtures/bad_007.tf - main - DLZ-007: Databricks workspace bad must set sku = "premium" |  | 8 tests |
| fixture bad_008.tf exists | yes |  |
| bad_008.tf is denied by DLZ-008 | yes | FAIL - policy/azure/fixtures/bad_008.tf - main - DLZ-008: azurerm_resource_group bare must declare a tags attribute |  | |
| connector sentence fixed | yes |  |
| Databricks trial needs pay-as-you-go | yes |  |
| testing answer mentions mocked apply | yes |  |
| purge step marked optional | yes |  |
| Policy checks section | yes |  |
| Policy checks right after 'What is tested' | yes |  |
| README links the policy section | yes |  |
| terraform/ untouched | yes |  |
| no secrets in repo files | yes |  |
| pytest tests | yes | 104 passed in 0.84s |
| required tests present | yes | 3 found |

Review: P1 adds DLZ-001–008 Conftest policies on the recorded hcl2 shape, 16 Rego tests, eight single-rule bad fixtures, a pinned conftest image, and the learning-page fixes. DLZ-006 allows /subscriptions/.../resourceGroups/... and denies subscription and management-group literals. Docs state policies read source. terraform/ was not edited. Acceptance and pytest passed.

For Amir: DLZ-006 unit tests never feed a resource-group literal or a management-group literal; the Rego does handle both. Policy checks text says CI runs Conftest, but ci.yml has no such step. The purge sentence uses awkward **optional**ly markdown.
