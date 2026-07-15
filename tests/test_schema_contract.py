"""Fast, dependency-free contract tests for the PostgreSQL schema."""

from __future__ import annotations

import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
TABLES_SQL = ROOT / "sql" / "01_schema" / "001_create_tables.sql"
INDEXES_SQL = ROOT / "sql" / "01_schema" / "002_create_indexes.sql"

EXPECTED_TABLES = {
    "customers",
    "categories",
    "products",
    "marketing_channels",
    "promocodes",
    "orders",
    "order_items",
    "payments",
    "shipments",
    "returns",
}


def normalized_sql(path: Path) -> str:
    if not path.exists():
        return ""
    return re.sub(r"\s+", " ", path.read_text(encoding="utf-8").lower()).strip()


class SchemaContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.tables_sql = normalized_sql(TABLES_SQL)
        cls.indexes_sql = normalized_sql(INDEXES_SQL)

    def test_schema_files_exist(self) -> None:
        self.assertTrue(TABLES_SQL.is_file(), f"Missing {TABLES_SQL.relative_to(ROOT)}")
        self.assertTrue(INDEXES_SQL.is_file(), f"Missing {INDEXES_SQL.relative_to(ROOT)}")

    def test_all_domain_tables_are_created_idempotently(self) -> None:
        created_tables = set(
            re.findall(r"create table if not exists core\.([a-z_]+)", self.tables_sql)
        )
        self.assertEqual(EXPECTED_TABLES, created_tables)

    def test_schema_is_applied_atomically(self) -> None:
        self.assertRegex(self.tables_sql, r"^begin;")
        self.assertRegex(self.tables_sql, r"commit;$")

    def test_order_relationships_are_explicit(self) -> None:
        expected_references = {
            "core.customers(customer_id)",
            "core.marketing_channels(channel_id)",
            "core.promocodes(promocode_id)",
            "core.orders(order_id)",
            "core.products(product_id)",
            "core.order_items(order_item_id)",
        }
        for reference in expected_references:
            with self.subTest(reference=reference):
                self.assertIn(f"references {reference}", self.tables_sql)

    def test_business_invariants_are_encoded(self) -> None:
        required_fragments = {
            "quantity > 0",
            "unit_price >= 0",
            "discount_amount >= 0",
            "discount_amount <= quantity * unit_price",
            "delivered_at >= shipped_at",
            "discount_value between 0 and 100",
        }
        for fragment in required_fragments:
            with self.subTest(fragment=fragment):
                self.assertIn(fragment, self.tables_sql)

    def test_delivery_requires_a_shipment_timestamp(self) -> None:
        self.assertIn(
            "shipment_status <> 'delivered' or (shipped_at is not null and delivered_at is not null)",
            self.tables_sql,
        )

    def test_completed_financial_events_require_completion_timestamps(self) -> None:
        self.assertIn(
            "payment_status not in ('succeeded', 'partially_refunded', 'refunded') or paid_at is not null",
            self.tables_sql,
        )
        self.assertIn(
            "return_status <> 'refunded' or (received_at is not null and refund_amount > 0)",
            self.tables_sql,
        )

    def test_historical_attribution_cannot_be_deleted(self) -> None:
        self.assertIn(
            "references core.marketing_channels(channel_id) on delete restrict",
            self.tables_sql,
        )
        self.assertIn(
            "references core.promocodes(promocode_id) on delete restrict",
            self.tables_sql,
        )

    def test_return_limits_are_enforced_transactionally(self) -> None:
        self.assertIn("create trigger trg_enforce_return_limits", self.tables_sql)
        self.assertIn("return_guard_version bigint not null default 0", self.tables_sql)
        self.assertIn(
            "set return_guard_version = return_guard_version + 1",
            self.tables_sql,
        )
        self.assertIn("prior_returned_quantity + new.quantity", self.tables_sql)
        self.assertIn("prior_refund_amount + new.refund_amount", self.tables_sql)

    def test_returned_order_items_cannot_be_repriced(self) -> None:
        self.assertIn("create trigger trg_protect_returned_order_item", self.tables_sql)
        self.assertIn("order item with returns cannot be repriced", self.tables_sql)

    def test_updated_at_columns_have_automatic_triggers(self) -> None:
        self.assertEqual(4, self.tables_sql.count("execute function core.set_updated_at()"))

    def test_category_cannot_be_its_own_parent(self) -> None:
        self.assertIn(
            "parent_category_id is null or parent_category_id <> category_id",
            self.tables_sql,
        )

    def test_line_total_is_database_generated(self) -> None:
        self.assertRegex(
            self.tables_sql,
            r"line_total numeric\(14,2\).*generated always as.*quantity \* unit_price.*discount_amount.*stored",
        )

    def test_order_items_snapshot_historical_unit_cost(self) -> None:
        self.assertIn(
            "unit_cost numeric(14,2) not null check (unit_cost >= 0)",
            self.tables_sql,
        )

    def test_money_uses_exact_numeric_types(self) -> None:
        self.assertNotRegex(self.tables_sql, r"\b(money|real|double precision)\b")
        self.assertGreaterEqual(self.tables_sql.count("numeric(14,2)"), 8)

    def test_foreign_keys_and_common_filters_are_indexed(self) -> None:
        required_index_expressions = {
            "lower(email)",
            "orders (customer_id)",
            "orders (order_date)",
            "orders (order_status)",
            "order_items (order_id)",
            "order_items (product_id)",
            "payments (order_id)",
            "returns (order_item_id)",
        }
        for expression in required_index_expressions:
            with self.subTest(expression=expression):
                self.assertIn(expression, self.indexes_sql)


if __name__ == "__main__":
    unittest.main()
