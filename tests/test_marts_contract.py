"""Static contracts for the four Power BI analytical marts."""

from __future__ import annotations

import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MART_DIR = ROOT / "sql" / "03_marts"
MART_FILES = {
    "mart_sales": "001_sales_mart.sql",
    "mart_customers": "002_customer_mart.sql",
    "mart_products": "003_product_mart.sql",
    "mart_marketing": "004_marketing_mart.sql",
}


def read_mart(filename: str) -> str:
    path = MART_DIR / filename
    return re.sub(r"\s+", " ", path.read_text(encoding="utf-8").lower()).strip()


class MartContractTests(unittest.TestCase):
    def test_exactly_four_numbered_mart_files_exist(self) -> None:
        actual = {path.name for path in MART_DIR.glob("*.sql")}
        self.assertEqual(set(MART_FILES.values()), actual)

    def test_each_file_creates_the_expected_view_transactionally(self) -> None:
        for view_name, filename in MART_FILES.items():
            with self.subTest(view=view_name):
                sql = read_mart(filename)
                self.assertTrue(sql.startswith("begin;"))
                self.assertIn(f"create or replace view mart.{view_name}", sql)
                self.assertTrue(sql.endswith("commit;"))

    def test_sales_mart_has_one_row_per_order_item_and_safe_return_aggregation(self) -> None:
        sql = read_mart(MART_FILES["mart_sales"])
        self.assertIn("group by order_item_id", sql)
        self.assertIn("r.return_status = 'refunded'", sql)
        self.assertIn("oi.order_item_id", sql)
        self.assertIn("oi.unit_cost", sql)
        self.assertNotIn("p.cost_price", sql)
        self.assertIn("as net_revenue", sql)
        self.assertIn("as gross_profit", sql)
        self.assertIn("as gross_margin_pct", sql)

    def test_sales_status_contract_is_explicit(self) -> None:
        sql = read_mart(MART_FILES["mart_sales"])
        for status in ("paid", "processing", "shipped", "delivered", "refunded"):
            self.assertIn(f"'{status}'", sql)
        self.assertIn("as is_recognized_sale", sql)

    def test_customer_mart_includes_rfm_and_avoids_wall_clock_time(self) -> None:
        sql = read_mart(MART_FILES["mart_customers"])
        for field in (
            "recency_days",
            "frequency_orders",
            "monetary_value",
            "rfm_code",
            "customer_segment",
            "average_order_value",
        ):
            self.assertIn(field, sql)
        self.assertNotIn("current_date", sql)
        self.assertIn("from core.customers", sql)

    def test_product_mart_contains_abc_and_return_metrics(self) -> None:
        sql = read_mart(MART_FILES["mart_products"])
        for field in (
            "return_rate_pct",
            "revenue_share_pct",
            "cumulative_revenue_share_pct",
            "abc_class",
            "is_slow_moving",
        ):
            self.assertIn(field, sql)
        self.assertIn("from core.products", sql)

    def test_marketing_mart_is_aggregated_by_channel_and_month(self) -> None:
        sql = read_mart(MART_FILES["mart_marketing"])
        for field in (
            "month_start",
            "recognized_orders",
            "new_customers",
            "repeat_orders",
            "sold_items",
            "returned_items",
            "resolved_payment_attempts",
            "cancel_rate_pct",
            "return_rate_pct",
            "payment_success_rate_pct",
            "average_delivery_days",
            "completed_delivery_intervals",
        ):
            self.assertIn(field, sql)
        self.assertIn("group by month_start", sql)
        self.assertIn("from core.orders as o", sql)
        self.assertIn("left join order_financials", sql)
        self.assertIn(
            "sum(om.completed_delivery_intervals) as completed_delivery_intervals",
            sql,
        )


if __name__ == "__main__":
    unittest.main()
