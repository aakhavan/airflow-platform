"""Z2 acceptance: Databricks workspace + access connector in the Azure module; AWS and GCP unchanged. Offline only."""
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from _common import check, finish, guarded, no_secrets, pytest_check, read  # noqa: E402
from _tf import module_checks  # noqa: E402

MOD = "terraform/modules/data-landing-zone-azure"
ENV = "terraform/envs/azure-dlz"


def static():
    main = read(f"{MOD}/main.tf")
    out = read(f"{MOD}/outputs.tf")
    check("workspace present", "azurerm_databricks_workspace" in main)
    check("workspace is premium", re.search(r'sku\s*=\s*"premium"', main) is not None)
    check("access connector present", "azurerm_databricks_access_connector" in main)
    check("both guarded by enable_databricks", len(re.findall(r"count\s*=\s*var\.enable_databricks", main)) >= 2)
    check("no public IP for clusters", re.search(r"no_public_ip\s*=\s*true", main) is not None)
    check("managed resource group named", "managed_resource_group_name" in main)
    check("connector reaches the lake", main.count("Storage Blob Data Contributor") >= 2)
    check("Databricks outputs", all(o in out for o in ("databricks_workspace_url", "access_connector_id")))
    check("still no secret values", "azurerm_key_vault_secret" not in main and "access_policy" not in main)
    check("env passes enable_databricks", "enable_databricks" in read(f"{ENV}/main.tf"))
    no_secrets()


guarded(static)
guarded(module_checks, MOD, ENV)
guarded(module_checks, "terraform/modules/airflow-vm-aws", "terraform/envs/aws")
guarded(module_checks, "terraform/modules/airflow-vm-gcp", "terraform/envs/gcp")
guarded(pytest_check, "tests", ["test_azure_dlz_databricks_premium_and_connector", "test_azure_dlz_databricks_optional",
                                 "test_azure_dlz_storage_locked_down", "test_gcp_module_has_no_external_ip_block"])
finish("Z2")
