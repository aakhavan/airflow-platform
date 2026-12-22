"""Offline checks for Azure DLZ Conftest policies (docs/spec.md §15)."""
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
POL = ROOT / "policy" / "azure"
IDS = [f"DLZ-00{i}" for i in range(1, 9)]


def test_policy_rule_ids_are_complete():
    text = "".join(p.read_text(encoding="utf-8") for p in POL.glob("*.rego") if not p.name.endswith("_test.rego"))
    missing = [i for i in IDS if f"{i}:" not in text]
    assert not missing, f"missing deny messages for {missing}"


def test_each_rule_has_a_bad_fixture():
    for i in range(1, 9):
        assert (POL / "fixtures" / f"bad_00{i}.tf").is_file()


def test_conftest_image_is_pinned():
    versions = yaml.safe_load((ROOT / "stack" / "versions.yaml").read_text(encoding="utf-8"))
    img = versions.get("policy", {}).get("conftest_image", "")
    assert img and ":" in img and not img.endswith(":latest")