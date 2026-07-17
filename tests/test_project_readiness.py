"""Portfolio documentation and end-to-end CI contracts."""

from __future__ import annotations

import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def read(relative_path: str) -> str:
    return (ROOT / relative_path).read_text(encoding="utf-8")


class ProjectReadinessTests(unittest.TestCase):
    def test_ci_executes_marts_reconciliation_and_query_smoke_suite(self) -> None:
        workflow = read(".github/workflows/sql-ci.yml")
        for path in (
            "sql/03_marts/001_sales_mart.sql",
            "sql/03_marts/004_marketing_mart.sql",
            "tests/sql/005_mart_reconciliation.sql",
            "tests/sql/006_analytics_smoke.sql",
        ):
            self.assertIn(path, workflow)

    def test_readme_reports_the_delivered_scope_and_honest_bi_status(self) -> None:
        readme = read("README.md").lower()
        for fact in (
            "18 000",
            "8 000",
            "45",
            "34",
            "mart_sales",
            "mart_customers",
            "mart_products",
            "mart_marketing",
            "ecommerce_dashboard.pbix",
            "desktop-validated",
        ):
            self.assertIn(fact, readme)
        self.assertNotIn("not visually validated", readme)
        self.assertIn("```mermaid", readme)
        self.assertNotIn("следующий этап", readme)

    def test_metric_dictionary_documents_every_dax_measure(self) -> None:
        dictionary = read("docs/metrics_dictionary.md")
        markers = re.findall(r"^\| M(\d{2}) \|", dictionary, flags=re.MULTILINE)
        self.assertEqual([f"{number:02d}" for number in range(1, 35)], markers)
        self.assertNotIn("будут добавляться", dictionary.lower())

    def test_dashboard_spec_defines_five_pages_and_validation_boundary(self) -> None:
        dashboard = read("docs/dashboard_description.md").lower()
        for page in range(1, 6):
            self.assertIn(f"page {page}", dashboard)
        for concept in ("visuals", "slicers", "interactions", "desktop-validated"):
            self.assertIn(concept, dashboard)
        self.assertNotIn("not visually validated", dashboard)

    def test_schema_docs_cover_all_marts_and_historical_unit_cost(self) -> None:
        schema = read("docs/database_schema.md").lower()
        for name in (
            "mart_sales",
            "mart_customers",
            "mart_products",
            "mart_marketing",
            "unit_cost",
        ):
            self.assertIn(name, schema)

    def test_resume_summary_exists_for_three_use_cases(self) -> None:
        summary = read("docs/resume_summary.md").lower()
        for heading in ("для резюме", "для github", "для собеседования"):
            self.assertIn(heading, summary)

    def test_plan_reports_built_dashboard_artifacts(self) -> None:
        plan = read("PROJECT_PLAN.md").lower()
        status = plan.split("## 1.", maxsplit=1)[0]
        self.assertIn("powerbi/ecommerce_dashboard.pbix", status)
        self.assertIn("powerbi/screenshots", status)
        self.assertNotIn("not visually validated", status)


if __name__ == "__main__":
    unittest.main()
