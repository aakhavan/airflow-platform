"""P1 acceptance: Conftest/Rego policies DLZ-001..008 for the Azure module, offline; learning-page fixes."""
import os
import re
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from _common import ROOT, check, finish, guarded, no_secrets, pytest_check, read, run, tail  # noqa: E402

MOD_MAIN = "terraform/modules/data-landing-zone-azure/main.tf"
POL = "policy/azure"
IDS = [f"DLZ-00{i}" for i in range(1, 9)]


def conftest_image() -> str:
    m = re.search(r"conftest_image:\s*\"?([^\s\"]+)\"?", read("stack/versions.yaml"))
    return m.group(1) if m else ""


def conftest(args: list[str], timeout: float = 600):
    env = {**os.environ, "NO_COLOR": "1"}
    if shutil.which("conftest"):
        return run(["conftest", *args], timeout=timeout, env=env)
    img = conftest_image() or "openpolicyagent/conftest:latest"
    return run(["docker", "run", "--rm", "-v", f"{ROOT.as_posix()}:/project", "-w", "/project", img, *args],
               timeout=timeout, env=env)


def files():
    rego = list((ROOT / POL).glob("*.rego")) if (ROOT / POL).is_dir() else []
    policies = [p for p in rego if not p.name.endswith("_test.rego")]
    tests = [p for p in rego if p.name.endswith("_test.rego")]
    check("policy files present", bool(policies), POL)
    check("rego unit tests present", bool(tests))
    text = "".join(p.read_text(encoding="utf-8", errors="replace") for p in policies)
    missing = [i for i in IDS if not re.search(rf"{i}:", text)]
    check("all rule IDs DLZ-001..008 in deny messages", not missing, f"missing: {missing}")
    check("deny rules", "deny" in text)
    img = conftest_image()
    check("conftest image pinned (not latest)", bool(img) and not img.endswith(":latest") and ":" in img, img)


def parse_dump():
    (ROOT / "logs").mkdir(exist_ok=True)
    r = conftest(["parse", "--parser", "hcl2", MOD_MAIN])
    (ROOT / "logs" / "p1-parse.json").write_text(r.stdout or r.stderr or "", encoding="utf-8")
    check("conftest can parse the module", r.returncode == 0, tail(r))


def verify():
    r = conftest(["verify", "-p", POL, "--no-color"])
    m = re.search(r"(\d+) tests?, (\d+) passed", r.stdout or "")
    n = int(m.group(2)) if m else 0
    check("conftest verify (Rego unit tests) pass", r.returncode == 0 and n >= len(IDS) * 2,
          f"{n} passed; " + tail(r))


def real_module_passes():
    tf = [f"terraform/modules/data-landing-zone-azure/{p.name}" for p in
          (ROOT / "terraform/modules/data-landing-zone-azure").glob("*.tf")]
    r = conftest(["test", "--parser", "hcl2", "-p", POL, "--no-color", *tf])
    check("real module passes every policy", r.returncode == 0 and "0 failures" in (r.stdout or ""), tail(r))


def bad_fixtures_fail():
    for i in range(1, 9):
        rel = f"{POL}/fixtures/bad_00{i}.tf"
        if not check(f"fixture bad_00{i}.tf exists", (ROOT / rel).is_file()):
            continue
        r = conftest(["test", "--parser", "hcl2", "-p", POL, "--no-color", rel])
        check(f"bad_00{i}.tf is denied by DLZ-00{i}", r.returncode != 0 and f"DLZ-00{i}" in (r.stdout or ""), tail(r))


def docs():
    page = read("docs/azure-dlz.md")
    lines = page.splitlines()
    check("connector sentence fixed", "on the connector’s principal" not in page and "on the connector's principal" not in page)
    check("Databricks trial needs pay-as-you-go",
          any("pay-as-you-go" in l.lower() and "databricks" in l.lower() for l in lines))
    check("testing answer mentions mocked apply", re.search(r"(command = apply|mocked? `?apply`?)", page) is not None)
    check("purge step marked optional", any("purge" in l.lower() and "optional" in l.lower() for l in lines))
    check("Policy checks section", re.search(r"^##\s+Policy checks", page, re.M) is not None and all(i in page for i in IDS))
    heads = re.findall(r"^##\s+(.+)$", page, re.M)
    try:
        ok = heads.index("Policy checks") == heads.index("What is tested and what is not") + 1
    except ValueError:
        ok = False
    check("Policy checks right after 'What is tested'", ok)
    check("README links the policy section", "azure-dlz.md" in read("README.md") and "olic" in read("README.md"))
    r = run(["git", "diff", "--name-only", "HEAD", "--", "terraform/"])
    check("terraform/ untouched", not (r.stdout or "").strip(), (r.stdout or "").strip()[:200])
    no_secrets()


guarded(files)
guarded(parse_dump)
guarded(verify)
guarded(real_module_passes)
guarded(bad_fixtures_fail)
guarded(docs)
guarded(pytest_check, "tests", ["test_policy_rule_ids_are_complete", "test_each_rule_has_a_bad_fixture",
                                 "test_conftest_image_is_pinned"])
finish("P1")
