"""Behavioral tests for deterministic e-commerce demo data generation."""

from __future__ import annotations

import csv
import tempfile
import unittest
from collections import Counter, defaultdict
from datetime import date
from pathlib import Path

from scripts.generate_demo_data import GenerationConfig, generate_dataset, write_dataset


class DemoDataGenerationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.config = GenerationConfig(
            seed=20260715,
            customer_count=120,
            product_count=60,
            category_count=12,
            order_count=600,
            start_date=date(2024, 1, 1),
            end_date=date(2025, 12, 31),
        )
        cls.dataset = generate_dataset(cls.config)

    def test_generation_is_deterministic(self) -> None:
        second_dataset = generate_dataset(self.config)
        self.assertEqual(self.dataset, second_dataset)

    def test_requested_entity_counts_are_created(self) -> None:
        self.assertEqual(self.config.customer_count, len(self.dataset["customers"]))
        self.assertEqual(self.config.product_count, len(self.dataset["products"]))
        self.assertEqual(self.config.category_count, len(self.dataset["categories"]))
        self.assertEqual(self.config.order_count, len(self.dataset["orders"]))
        self.assertGreater(len(self.dataset["order_items"]), self.config.order_count)

    def test_all_foreign_keys_resolve(self) -> None:
        customer_ids = {row["customer_id"] for row in self.dataset["customers"]}
        product_ids = {row["product_id"] for row in self.dataset["products"]}
        order_ids = {row["order_id"] for row in self.dataset["orders"]}
        order_item_ids = {row["order_item_id"] for row in self.dataset["order_items"]}

        self.assertTrue(
            all(row["customer_id"] in customer_ids for row in self.dataset["orders"])
        )
        self.assertTrue(
            all(row["order_id"] in order_ids for row in self.dataset["order_items"])
        )
        self.assertTrue(
            all(row["product_id"] in product_ids for row in self.dataset["order_items"])
        )
        self.assertTrue(
            all(row["order_item_id"] in order_item_ids for row in self.dataset["returns"])
        )

    def test_order_item_financial_invariants_hold(self) -> None:
        for row in self.dataset["order_items"]:
            with self.subTest(order_item_id=row["order_item_id"]):
                self.assertGreater(row["quantity"], 0)
                self.assertGreaterEqual(row["unit_price"], 0)
                self.assertGreaterEqual(row["unit_cost"], 0)
                self.assertGreaterEqual(row["discount_amount"], 0)
                self.assertLessEqual(
                    row["discount_amount"], row["quantity"] * row["unit_price"]
                )

    def test_returns_are_realistic_and_do_not_exceed_purchases(self) -> None:
        returned_order_ids = {
            row["order_item_id"] for row in self.dataset["returns"]
        }
        return_share = len(returned_order_ids) / len(self.dataset["orders"])
        self.assertGreaterEqual(return_share, 0.03)
        self.assertLessEqual(return_share, 0.10)

        items = {
            row["order_item_id"]: row for row in self.dataset["order_items"]
        }
        for row in self.dataset["returns"]:
            item = items[row["order_item_id"]]
            line_total = item["quantity"] * item["unit_price"] - item["discount_amount"]
            self.assertLessEqual(row["quantity"], item["quantity"])
            self.assertLessEqual(row["refund_amount"], line_total)

    def test_payment_refund_status_matches_completed_return_amount(self) -> None:
        items = {
            row["order_item_id"]: row for row in self.dataset["order_items"]
        }
        completed_refunds = defaultdict(int)
        for row in self.dataset["returns"]:
            if row["return_status"] == "refunded":
                order_id = items[row["order_item_id"]]["order_id"]
                completed_refunds[order_id] += row["refund_amount"]

        order_totals = defaultdict(int)
        for row in self.dataset["order_items"]:
            order_totals[row["order_id"]] += (
                row["quantity"] * row["unit_price"] - row["discount_amount"]
            )

        completed_payments = {
            row["order_id"]: row
            for row in self.dataset["payments"]
            if row["payment_status"] in {
                "succeeded",
                "partially_refunded",
                "refunded",
            }
        }
        refunded_orders = {
            row["order_id"]
            for row in self.dataset["orders"]
            if row["order_status"] == "refunded"
        }
        for order_id in refunded_orders:
            payment = completed_payments[order_id]
            refunded_amount = completed_refunds[order_id]
            self.assertGreater(refunded_amount, 0)
            if refunded_amount == order_totals[order_id]:
                self.assertEqual("refunded", payment["payment_status"])
            else:
                self.assertLess(refunded_amount, order_totals[order_id])
                self.assertEqual("partially_refunded", payment["payment_status"])

    def test_dataset_contains_repeat_customers_and_seasonality(self) -> None:
        customer_orders = Counter(row["customer_id"] for row in self.dataset["orders"])
        repeat_share = sum(count > 1 for count in customer_orders.values()) / len(
            customer_orders
        )
        self.assertGreater(repeat_share, 0.40)

        monthly_orders = Counter(row["order_date"].month for row in self.dataset["orders"])
        peak_average = (monthly_orders[11] + monthly_orders[12]) / 2
        quiet_average = (monthly_orders[2] + monthly_orders[3]) / 2
        self.assertGreater(peak_average, quiet_average)

    def test_writer_emits_all_csv_files_with_headers(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory)
            write_dataset(self.dataset, output)

            self.assertEqual(set(self.dataset), {path.stem for path in output.glob("*.csv")})
            for table_name, rows in self.dataset.items():
                with self.subTest(table=table_name):
                    with (output / f"{table_name}.csv").open(
                        encoding="utf-8", newline=""
                    ) as handle:
                        reader = csv.DictReader(handle)
                        self.assertEqual(list(rows[0]), reader.fieldnames)
                        self.assertEqual(len(rows), sum(1 for _ in reader))


if __name__ == "__main__":
    unittest.main()
