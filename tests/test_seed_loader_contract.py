"""Static contract for the psql CSV loader."""

from __future__ import annotations

import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
LOADER = ROOT / "sql" / "02_seed" / "001_load_demo_data.sql"


class SeedLoaderContractTests(unittest.TestCase):
    def test_loader_covers_every_core_table_in_dependency_order(self) -> None:
        sql = LOADER.read_text(encoding="utf-8").lower()
        expected_order = [
            "categories",
            "marketing_channels",
            "promocodes",
            "customers",
            "products",
            "orders",
            "order_items",
            "payments",
            "shipments",
            "returns",
        ]
        positions = [sql.index(f"\\copy core.{table}") for table in expected_order]
        self.assertEqual(positions, sorted(positions))

    def test_loader_is_transactional_and_resets_identity_sequences(self) -> None:
        sql = LOADER.read_text(encoding="utf-8").lower().strip()
        self.assertTrue(sql.startswith("\\set on_error_stop on"))
        self.assertIn("begin;", sql)
        self.assertTrue(sql.endswith("commit;"))
        self.assertGreaterEqual(sql.count("setval(pg_get_serial_sequence"), 10)


if __name__ == "__main__":
    unittest.main()

