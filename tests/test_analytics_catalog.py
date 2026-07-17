"""Portfolio contract for the 45-query analytical SQL catalog."""

from __future__ import annotations

import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
QUERY_DIR = ROOT / "sql" / "04_analytics_queries"
EXPECTED_FILES = {
    "01_sales_metrics.sql": 10,
    "02_customer_metrics.sql": 8,
    "03_product_metrics.sql": 8,
    "04_marketing_metrics.sql": 6,
    "05_returns_metrics.sql": 5,
    "06_window_functions.sql": 8,
}


class AnalyticsCatalogTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.files = sorted(QUERY_DIR.glob("*.sql"))
        cls.catalog = "\n".join(path.read_text(encoding="utf-8") for path in cls.files)
        cls.catalog_lower = cls.catalog.lower()

    def test_exactly_six_topic_files_exist(self) -> None:
        self.assertEqual(set(EXPECTED_FILES), {path.name for path in self.files})

    def test_catalog_contains_exactly_q01_through_q45_once(self) -> None:
        markers = re.findall(r"^-- Q(\d{2}):", self.catalog, flags=re.MULTILINE)
        self.assertEqual([f"{number:02d}" for number in range(1, 46)], sorted(markers))
        self.assertEqual(45, len(set(markers)))

    def test_each_topic_file_has_its_expected_query_count(self) -> None:
        for filename, expected_count in EXPECTED_FILES.items():
            with self.subTest(file=filename):
                sql = (QUERY_DIR / filename).read_text(encoding="utf-8")
                self.assertEqual(
                    expected_count,
                    len(re.findall(r"^-- Q\d{2}:", sql, flags=re.MULTILINE)),
                )
                self.assertTrue(sql.startswith("\\set ON_ERROR_STOP on"))

    def test_catalog_demonstrates_advanced_sql_techniques(self) -> None:
        required_fragments = (
            " join ",
            "with ",
            "row_number() over",
            "rank() over",
            "lag(",
            "sum(",
            " over (",
            "filter (where",
            "ntile(",
            "date_trunc(",
            "nullif(",
        )
        normalized = re.sub(r"\s+", " ", self.catalog_lower)
        for fragment in required_fragments:
            with self.subTest(fragment=fragment):
                self.assertIn(fragment, normalized)

    def test_advanced_business_methods_are_documented(self) -> None:
        for label in ("rfm", "abc", "cohort", "retention", "seasonality", "top 20%"):
            with self.subTest(label=label):
                self.assertIn(label, self.catalog_lower)

    def test_queries_are_reproducible_and_use_the_marts(self) -> None:
        self.assertNotIn("current_date", self.catalog_lower)
        for mart in ("mart_sales", "mart_customers", "mart_products", "mart_marketing"):
            self.assertIn(f"mart.{mart}", self.catalog_lower)

    def test_cohort_retention_includes_zero_activity_months_until_analysis_date(self) -> None:
        sql = (QUERY_DIR / "02_customer_metrics.sql").read_text(encoding="utf-8").lower()
        q17 = sql.split("-- q17:", maxsplit=1)[1].split("-- q18:", maxsplit=1)[0]
        self.assertIn("analysis_month", q17)
        self.assertIn("generate_series", q17)
        self.assertIn("coalesce(a.active_customers, 0)", q17)

    def test_headline_kpis_use_the_same_complete_month_cutoff_as_power_bi(self) -> None:
        sql = (QUERY_DIR / "01_sales_metrics.sql").read_text(encoding="utf-8").lower()
        q01 = sql.split("-- q01:", maxsplit=1)[1].split("-- q02:", maxsplit=1)[0]

        self.assertIn("reporting_context", q01)
        self.assertIn("case", q01)
        self.assertIn("max(order_date)", q01)
        self.assertIn("date_trunc('month', max_fact_date)", q01)
        self.assertIn("interval '1 month - 1 day'", q01)
        self.assertIn("interval '1 day'", q01)
        self.assertIn("order_date <= rc.last_complete_date", q01)


if __name__ == "__main__":
    unittest.main()
