"""Z3 acceptance: learning page, README section, runbook. Docs only; Terraform untouched since Z2."""
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from _common import ROOT, check, finish, guarded, no_secrets, pytest_check, read  # noqa: E402

PAGE = "docs/azure-dlz.md"
SECTIONS = ["What this is", "The parts", "How access works without keys", "How other projects use it",
            "What is tested and what is not", "First real apply", "Interview answers"]
UUID = re.compile(r"\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b", re.I)


def docs():
    page = read(PAGE)
    check("learning page exists", bool(page))
    heads = re.findall(r"^#{2,3}\s+(.+)$", page, re.M)
    missing = [s for s in SECTIONS if not any(h.strip().startswith(s) for h in heads)]
    check("all sections, in order", not missing and [next(i for i, h in enumerate(heads) if h.startswith(s)) for s in SECTIONS] == sorted(
        next(i for i, h in enumerate(heads) if h.startswith(s)) for s in SECTIONS), f"missing: {missing}")
    blocks = re.findall(r"```mermaid\s*\n\s*(\S+)", page)
    check("a mermaid diagram with a type", bool(blocks) and all(b.split()[0] in ("flowchart", "graph", "sequenceDiagram") for b in blocks))
    check("twins table names GCP and AWS", "GCP" in page and "AWS" in page and "|" in page)
    check("runbook has destroy and budget alert", "terraform destroy" in page and "budget" in page.lower())
    check("prices marked to check", "check current pricing" in page.lower())
    check("no real IDs", not UUID.search(page), (UUID.search(page) or [""])[0] if UUID.search(page) else "")
    check("no claim of a real apply", not re.search(r"\b(was|were|has been) (applied|deployed)\b", page, re.I))
    readme = read("README.md")
    check("README links the page", "docs/azure-dlz.md" in readme and "Azure" in readme)
    for link in re.findall(r"\]\((?!https?://|#)([^)#]+)", page):
        check(f"link {link} resolves", (ROOT / "docs" / link).exists() or (ROOT / link).exists())
    tf_changed = [p for p in (ROOT / "terraform").rglob("*.tf")]
    check("terraform files still present", bool(tf_changed))
    no_secrets()


guarded(docs)
guarded(pytest_check, "tests")
finish("Z3")
