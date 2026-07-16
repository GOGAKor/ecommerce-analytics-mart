"""Contract tests for the native PostgreSQL bootstrap entrypoint."""

from __future__ import annotations

import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
BOOTSTRAP = ROOT / "scripts" / "bootstrap_database.ps1"
README = ROOT / "README.md"


class DatabaseBootstrapTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.script = (
            BOOTSTRAP.read_text(encoding="utf-8") if BOOTSTRAP.exists() else ""
        )
        cls.normalized = " ".join(cls.script.lower().split())

    def test_native_postgres_bootstrap_exists(self) -> None:
        self.assertTrue(BOOTSTRAP.is_file(), f"Missing {BOOTSTRAP.relative_to(ROOT)}")

    def test_bootstrap_fails_fast_and_resolves_paths_from_repo_root(self) -> None:
        self.assertIn("$erroractionpreference = 'stop'", self.normalized)
        self.assertIn("$repoRoot", self.script)
        self.assertIn("Get-Command psql", self.script)

    def test_credentials_are_prompted_securely_and_not_written_to_commands(self) -> None:
        self.assertIn("Read-Host -AsSecureString", self.script)
        self.assertGreaterEqual(self.script.count("Get-DatabasePassword"), 3)
        self.assertIn("$env:PGPASSWORD", self.script)
        self.assertIn("finally", self.normalized)
        self.assertNotIn("--password=", self.normalized)

    def test_bootstrap_creates_missing_role_and_database(self) -> None:
        self.assertIn("CREATE ROLE", self.script)
        self.assertIn("CREATE DATABASE", self.script)
        self.assertIn("\\gexec", self.script)

    def test_existing_database_requires_explicit_destructive_reset(self) -> None:
        self.assertIn("[switch]$ResetData", self.script)
        self.assertIn("$databaseExists -and -not $ResetData", self.script)
        self.assertLess(
            self.script.find("$databaseExists -and -not $ResetData"),
            self.script.find("sql/02_seed/001_load_demo_data.sql"),
        )

    def test_existing_role_password_is_changed_only_by_explicit_request(self) -> None:
        self.assertIn("[switch]$ResetRolePassword", self.script)
        self.assertIn("if ($ResetRolePassword)", self.script)
        self.assertIn("ALTER ROLE", self.script)

    def test_admin_and_reserved_resources_cannot_be_application_targets(self) -> None:
        self.assertIn("$AppUser -eq $AdminUser", self.script)
        self.assertIn("$AppUser -match '^pg_'", self.script)
        self.assertIn("@('postgres', 'template0', 'template1')", self.script)

    def test_existing_privileged_role_cannot_be_application_target(self) -> None:
        for attribute in (
            "rolsuper",
            "rolcreaterole",
            "rolcreatedb",
            "rolreplication",
            "rolbypassrls",
        ):
            self.assertIn(attribute, self.script)
        self.assertIn("$objectState.RolePrivileged", self.script)

    def test_skip_generation_does_not_require_python(self) -> None:
        skip_guard = self.script.find("if (-not $SkipDataGeneration)")
        python_lookup = self.script.find("Get-Command python")
        self.assertNotEqual(-1, skip_guard)
        self.assertGreater(python_lookup, skip_guard)

    def test_bootstrap_runs_the_complete_database_pipeline(self) -> None:
        required_steps = (
            "scripts.generate_demo_data",
            "sql/01_schema/001_create_tables.sql",
            "sql/01_schema/002_create_indexes.sql",
            "sql/02_seed/001_load_demo_data.sql",
            "sql/03_marts",
            "tests/sql",
        )
        positions = [self.script.find(step) for step in required_steps]
        self.assertNotIn(-1, positions)
        self.assertEqual(sorted(positions), positions)

    def test_readme_documents_the_one_command_native_postgres_setup(self) -> None:
        readme = README.read_text(encoding="utf-8")
        self.assertIn("scripts/bootstrap_database.ps1", readme)
        self.assertIn("POSTGRES_ADMIN_PASSWORD", readme)
        self.assertIn("POSTGRES_PASSWORD", readme)


if __name__ == "__main__":
    unittest.main()
