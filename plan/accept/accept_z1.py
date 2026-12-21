"""Z1 acceptance: Azure data landing zone part 1 (lake, vault, identity, env). Offline only, no Azure calls."""
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from _common import ROOT, check, finish, guarded, no_secrets, pytest_check, read  # noqa: E402
from _tf import module_checks  # noqa: E402

MOD = "terraform/modules/data-landing-zone-azure"
ENV = "terraform/envs/azure-dlz"


def has(text: str, pattern: str) -> bool:
    return re.search(pattern, text, re.M) is not None


def static():
    main = read(f"{MOD}/main.tf")
    var = read(f"{MOD}/variables.tf")
    out = read(f"{MOD}/outputs.tf")
    ver = read(f"{MOD}/versions.tf")
    check("module main.tf exists", bool(main))
    check("azurerm pinned to 4.x", has(ver, r'hashicorp/azurerm') and has(ver, r'version\s*=\s*"~>\s*4\.'))
    check("lake is ADLS Gen2 (HNS on)", has(main, r"is_hns_enabled\s*=\s*true"))
    check("shared keys off", has(main, r"shared_access_key_enabled\s*=\s*false"))
    check("no public blobs", has(main, r"allow_nested_items_to_be_public\s*=\s*false"))
    check("TLS 1.2", has(main, r'min_tls_version\s*=\s*"TLS1_2"'))
    check("containers from a variable", "azurerm_storage_container" in main and all(c in var for c in ("bronze", "silver", "gold")))
    check("key vault uses RBAC", "azurerm_key_vault" in main and has(main, r"(rbac_authorization_enabled|enable_rbac_authorization)\s*=\s*true"))
    check("no key vault access policies", "access_policy" not in main)
    check("Terraform holds no secret values", "azurerm_key_vault_secret" not in main)
    check("user-assigned identity", "azurerm_user_assigned_identity" in main)
    check("data-plane roles", "Storage Blob Data Contributor" in main and "Key Vault Secrets User" in main)
    check("no subscription-scope roles", not has(main, r'scope\s*=\s*"/subscriptions/[^"]*"\s*$'))
    check("no Databricks yet (Z2)", "azurerm_databricks_workspace" not in main)
    leaky = [w for w in ("primary_access_key", "connection_string", "sas") if w in out.lower()]
    check("outputs carry no keys", not leaky, ", ".join(leaky))
    check("outputs present", all(o in out for o in ("storage_account_name", "key_vault_uri", "identity_client_id", "container_urls")))
    check("mock provider tests", "mock_provider \"azurerm\"" in "".join(p.read_text(encoding="utf-8") for p in (ROOT / MOD / "tests").glob("*.tftest.hcl")) if (ROOT / MOD / "tests").is_dir() else False)
    env_main = read(f"{ENV}/main.tf")
    check("env configures azurerm with Entra storage auth", has(env_main, r"storage_use_azuread\s*=\s*true") and "features" in env_main)
    check("env has no backend block", "backend " not in env_main and not (ROOT / ENV / "backend.tf").exists())
    check("example tfvars only", (ROOT / ENV / "terraform.tfvars.example").is_file() and not (ROOT / ENV / "terraform.tfvars").exists())
    check("azurerm recorded in versions.yaml", "hashicorp/azurerm" in read("stack/versions.yaml"))
    no_secrets()


guarded(static)
guarded(module_checks, MOD, ENV)
guarded(pytest_check, "tests", ["test_azure_dlz_versions_recorded", "test_azure_dlz_storage_locked_down",
                                 "test_azure_dlz_key_vault_rbac_only", "test_azure_dlz_env_shape"])
finish("Z1")
