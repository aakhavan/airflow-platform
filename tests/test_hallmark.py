"""Offline checks for the default registry, projects/hallmark.yaml, and stack/.env.example."""
from __future__ import annotations

from pathlib import Path
from urllib.parse import parse_qs, urlsplit

import yaml

from airflow_platform import projects, views

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_REGISTRY = ROOT / "projects" / "projects.yaml"
HALLMARK_REGISTRY = ROOT / "projects" / "hallmark.yaml"
ENV_EXAMPLE = ROOT / "stack" / ".env.example"

# Every name stack/.env.example may set, with the only value it may have: the documented local
# defaults of the official Airflow 3.3.2 compose file plus the platform's Docker proxy endpoint.
ALLOWED_ENV = {
    "AIRFLOW_UID": "50000",
    "AIRFLOW_PORT": "8080",
    "_AIRFLOW_WWW_USER_USERNAME": "airflow",
    "_AIRFLOW_WWW_USER_PASSWORD": "airflow",
    "FERNET_KEY": "",
    "AIRFLOW_VAR_DOCKER_URL": "tcp://docker-proxy:2375",
}


def _load_yaml(path: Path) -> dict:
    return yaml.safe_load(path.read_text(encoding="utf-8"))


def _hallmark() -> dict:
    [hm] = [p for p in _load_yaml(HALLMARK_REGISTRY)["projects"] if p.get("name") == "hallmark"]
    return hm


def _env_example() -> dict[str, str]:
    out = {}
    for line in ENV_EXAMPLE.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        name, sep, value = line.partition("=")
        assert sep, f"not NAME=value: {line!r}"
        assert name not in out, f"duplicate {name}"
        out[name] = value.strip("\"")  # compose env files allow quoted values
    return out


def test_default_registry_has_only_examples():
    raw = _load_yaml(DEFAULT_REGISTRY)
    assert views.registry_errors(raw) == []
    assert [p["name"] for p in raw["projects"]] == ["examples"]
    examples = raw["projects"][0]
    assert "view" not in examples and "task_link" not in examples

    loaded = projects.load(DEFAULT_REGISTRY)
    assert [p.name for p in loaded] == ["examples"]
    assert loaded[0].dags.local == (ROOT / "dags" / "examples").resolve()


def test_hallmark_registry_has_view_and_link():
    raw = _load_yaml(HALLMARK_REGISTRY)
    assert views.registry_errors(raw) == []
    assert [p["name"] for p in raw["projects"]] == ["examples", "hallmark"]
    examples = raw["projects"][0]
    assert "view" not in examples and "task_link" not in examples

    hm = _hallmark()
    assert hm["dags"]["local"] == "../../hallmark/airflow/dags"
    assert hm["dags"]["git"] == {
        "repo_url": "https://github.com/aakhavan/hallmark",
        "subdir": "airflow/dags",
        "tracking_ref": "main",
    }
    assert hm["view"] == {"label": "Hallmark", "url": "http://localhost:8501"}
    assert hm["task_link"]["dag_prefix"] == "governor_"

    out = views.views_for(raw["projects"])
    assert {(v["destination"], v["name"], v["href"]) for v in out} == {
        ("nav", "Hallmark", "http://localhost:8501"),
        ("dag", "Hallmark", "http://localhost:8501"),
    }
    assert views.link_for(hm, "hello_workload", "r", "hello") == ""


def test_hallmark_link_targets_profiles_page():
    hm = _hallmark()
    run_id = "manual__2026-11-13T19:14:22.354427+00:00"
    url = views.link_for(hm, "governor_profile_raw", run_id, "profile")
    parts = urlsplit(url)
    assert f"{parts.scheme}://{parts.netloc}" == hm["view"]["url"]
    assert parts.path == "/Profiles"
    # the file-safe run id: the DAG names the profile file with ":" replaced by "_"
    assert parse_qs(parts.query) == {"run_id": [run_id.replace(":", "_")]}


def test_env_example_has_no_values_beyond_documented_defaults():
    env = _env_example()
    extra = sorted(set(env) - set(ALLOWED_ENV))
    assert not extra, f"undocumented names in .env.example: {extra}"
    wrong = sorted(k for k, v in env.items() if v != ALLOWED_ENV[k])
    assert not wrong, f"values other than the documented defaults: {wrong}"
    assert "AIRFLOW_VAR_DOCKER_URL" in env
    assert not [k for k in env if "GOVERNOR" in k.upper()]
