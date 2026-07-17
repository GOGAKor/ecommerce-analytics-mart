"""Contracts for source-controlled Power BI build assets."""

from __future__ import annotations

import json
import re
import struct
import unittest
import zipfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
POWERBI = ROOT / "powerbi"


class PowerBIAssetTests(unittest.TestCase):
    def test_theme_is_valid_and_has_a_portfolio_palette(self) -> None:
        theme = json.loads((POWERBI / "theme" / "ecommerce_theme.json").read_text(encoding="utf-8"))
        self.assertEqual("E-commerce Analytics", theme["name"])
        self.assertGreaterEqual(len(theme["dataColors"]), 8)
        self.assertIn("background", theme)
        self.assertIn("foreground", theme)

    def test_connection_shortcut_has_no_credentials(self) -> None:
        path = POWERBI / "ecommerce_analytics.pbids"
        raw = path.read_text(encoding="utf-8")
        connection = json.loads(raw)
        self.assertEqual("0.1", connection["version"])
        self.assertEqual(1, len(connection["connections"]))
        self.assertEqual("Import", connection["connections"][0]["mode"])
        self.assertNotRegex(raw.lower(), r"password|secret|token")

    def test_four_power_query_sources_target_the_four_marts(self) -> None:
        query_dir = POWERBI / "power_query"
        files = sorted(query_dir.glob("*.pq"))
        self.assertEqual(4, len(files))
        combined = "\n".join(path.read_text(encoding="utf-8") for path in files).lower()
        for mart in ("mart_sales", "mart_customers", "mart_products", "mart_marketing"):
            self.assertIn(f"mart.{mart}", combined)
        self.assertNotIn("password", combined)

    def test_dax_catalog_contains_exactly_34_documented_measures(self) -> None:
        dax = (POWERBI / "dax" / "measures.dax").read_text(encoding="utf-8")
        self.assertTrue(dax.startswith("DEFINE\n"))
        self.assertIn("\nEVALUATE\n", dax)
        markers = re.findall(r"^// M(\d{2}):", dax, flags=re.MULTILINE)
        self.assertEqual([f"{number:02d}" for number in range(1, 35)], markers)
        self.assertEqual(34, len(re.findall(r"^MEASURE ", dax, flags=re.MULTILINE)))
        for function in ("DIVIDE(", "CALCULATE(", "DATEADD(", "DISTINCTCOUNT("):
            self.assertIn(function, dax)

        payment_measure = re.search(
            r"// M31:.*?MEASURE .*?= (.*)", dax, flags=re.DOTALL
        )
        self.assertIsNotNone(payment_measure)
        self.assertIn("[resolved_payment_attempts]", payment_measure.group(1))

        new_customer_measure = re.search(
            r"// M11:.*?MEASURE .*?= (.*?)(?=\n\n// M12:)",
            dax,
            flags=re.DOTALL,
        )
        self.assertIsNotNone(new_customer_measure)
        self.assertIn("MIN('Date'[Date])", new_customer_measure.group(1))
        self.assertIn("MAX('Date'[Date])", new_customer_measure.group(1))

        delivery_measure = re.search(
            r"// M30:.*?MEASURE .*?= (.*?)(?=\n\n// M31:)",
            dax,
            flags=re.DOTALL,
        )
        self.assertIsNotNone(delivery_measure)
        self.assertIn("[completed_delivery_intervals]", delivery_measure.group(1))

    def test_build_guide_is_explicit_about_desktop_validation(self) -> None:
        guide = (POWERBI / "BUILD_GUIDE.md").read_text(encoding="utf-8").lower()
        self.assertIn("power bi desktop", guide)
        self.assertIn("five pages", guide)
        self.assertIn("desktop-validated", guide)
        self.assertNotIn("not visually validated", guide)
        self.assertIn("ecommerce_dashboard.pbix", guide)
        self.assertIn("apply_model.ps1", guide)
        self.assertIn("msmdsrv.port.txt", guide)
        self.assertNotIn("keep inactive", guide)

    def test_final_pbix_has_five_nonempty_pages_and_registered_theme(self) -> None:
        pbix = POWERBI / "ecommerce_dashboard.pbix"
        self.assertGreater(pbix.stat().st_size, 1_000_000)

        with zipfile.ZipFile(pbix) as archive:
            layout = json.loads(archive.read("Report/Layout").decode("utf-16-le"))
            registered_resources = {
                name
                for name in archive.namelist()
                if name.startswith("Report/StaticResources/RegisteredResources/")
            }

        expected_pages = [
            "Overview",
            "Sales Analysis",
            "Products",
            "Customers",
            "Marketing & Operations",
        ]
        self.assertEqual(expected_pages, [page["displayName"] for page in layout["sections"]])
        self.assertTrue(all(len(page["visualContainers"]) == 6 for page in layout["sections"]))
        for page in layout["sections"]:
            visual_types = [
                json.loads(visual["config"])["singleVisual"]["visualType"]
                for visual in page["visualContainers"]
            ]
            self.assertIn("slicer", visual_types)
        self.assertTrue(any("E-commerce_Analytics" in name for name in registered_resources))

    def test_five_page_screenshots_are_present_and_full_size(self) -> None:
        screenshot_dir = POWERBI / "screenshots"
        expected = {
            "overview.png",
            "sales_analysis.png",
            "products.png",
            "customers.png",
            "marketing_operations.png",
        }
        screenshots = {path.name for path in screenshot_dir.glob("*.png")}
        self.assertEqual(expected, screenshots)

        for name in expected:
            path = screenshot_dir / name
            self.assertGreater(path.stat().st_size, 10_000)
            with path.open("rb") as stream:
                self.assertEqual(b"\x89PNG\r\n\x1a\n", stream.read(8))
                stream.read(8)
                width, height = struct.unpack(">II", stream.read(8))
            self.assertGreaterEqual(width, 1_000)
            self.assertGreaterEqual(height, 600)

    def test_channel_measures_use_the_channel_month_fact(self) -> None:
        dax = (POWERBI / "dax" / "measures.dax").read_text(encoding="utf-8")
        channel_measures = dax.split("// M22:", maxsplit=1)[1].split(
            "// M25:", maxsplit=1
        )[0]
        self.assertIn("'mart_marketing'[net_revenue]", channel_measures)
        self.assertIn("'mart_marketing'[recognized_orders]", channel_measures)

        return_rate_measure = dax.split("// M27:", maxsplit=1)[1].split(
            "// M28:", maxsplit=1
        )[0]
        self.assertIn("'mart_marketing'[returned_items]", return_rate_measure)
        self.assertIn("'mart_marketing'[sold_items]", return_rate_measure)

    def test_time_intelligence_variables_do_not_shadow_dax_functions(self) -> None:
        dax = (POWERBI / "dax" / "measures.dax").read_text(encoding="utf-8")

        self.assertNotRegex(dax, r"\bVAR\s+(?:PreviousMonth|PreviousYear)\b")
        self.assertIn("VAR PriorMonthRevenue", dax)
        self.assertIn("VAR PriorYearRevenue", dax)

    def test_customer_kpis_respect_the_date_filter_context(self) -> None:
        dax = (POWERBI / "dax" / "measures.dax").read_text(encoding="utf-8")
        customer_kpis = dax.split("// M12:", maxsplit=1)[1].split(
            "// M16:", maxsplit=1
        )[0]

        self.assertIn("'mart_sales'[order_id]", customer_kpis)
        self.assertIn("'mart_sales'[customer_id]", customer_kpis)
        self.assertIn("'mart_sales'[is_recognized_sale] = TRUE()", customer_kpis)
        self.assertIn("[Net Revenue]", customer_kpis)
        self.assertIn("[Orders]", customer_kpis)
        self.assertNotIn("lifetime_net_revenue", customer_kpis)
        self.assertNotIn("recognized_order_count", customer_kpis)

    def test_model_script_refreshes_and_validates_the_complete_model(self) -> None:
        script = (POWERBI / "scripts" / "apply_model.ps1").read_text(encoding="utf-8")

        self.assertIn("[string]$MeasuresPath = ''", script)
        self.assertIn("[string]::IsNullOrWhiteSpace($MeasuresPath)", script)
        self.assertIn(
            "$model.RequestRefresh([Microsoft.AnalysisServices.Tabular.RefreshType]::Full)",
            script,
        )
        self.assertIn("$date.DataCategory = 'Time'", script)
        self.assertIn("$date.Columns['Date'].IsKey = $true", script)
        self.assertIn("cohort_month", script)
        self.assertIn("purchase_cohort_month", script)
        self.assertIn("RELATED(''mart_customers''[purchase_cohort_month])", script)
        self.assertIn("cohort_age_months", script)
        self.assertIn("VAR MinFactDate", script)
        self.assertIn("VAR MaxFactDate", script)
        self.assertIn("DATE(YEAR(MaxFactDate), 12, 31)", script)
        self.assertNotIn("DATE(2024, 1, 1), DATE(2025, 12, 31)", script)
        self.assertIn("RelationshipStates", script)
        self.assertIn("MeasureErrors", script)

    def test_model_builds_a_complete_cohort_age_grid(self) -> None:
        script = (POWERBI / "scripts" / "apply_model.ps1").read_text(encoding="utf-8")

        self.assertIn("Cohort Grid", script)
        self.assertIn("GENERATESERIES", script)
        self.assertIn("Cohort Month", script)
        self.assertIn("Cohort Age Months", script)
        self.assertIn("is_recognized_sale", script)

    def test_report_filters_out_the_latest_incomplete_month(self) -> None:
        script = (POWERBI / "scripts" / "apply_model.ps1").read_text(encoding="utf-8")

        self.assertIn("VAR LastCompleteDate", script)
        self.assertIn("EOMONTH (MaxFactDate, -1)", script)
        self.assertIn('"Is Complete Month"', script)

        with zipfile.ZipFile(POWERBI / "ecommerce_dashboard.pbix") as archive:
            layout = json.loads(archive.read("Report/Layout").decode("utf-16-le"))

        report_filters = json.loads(layout["filters"])
        self.assertEqual(1, len(report_filters))
        self.assertEqual(
            "Is Complete Month",
            report_filters[0]["expression"]["Column"]["Property"],
        )
        self.assertEqual(
            "true",
            report_filters[0]["filter"]["Where"][0]["Condition"]["In"]["Values"][0][0]["Literal"]["Value"],
        )
        self.assertTrue(all(json.loads(page["filters"]) == [] for page in layout["sections"]))
        self.assertNotIn("Jan 2026 partial", json.dumps(layout))

    def test_cohort_retention_measures_are_model_ready(self) -> None:
        dax = (POWERBI / "dax" / "measures.dax").read_text(encoding="utf-8")

        cohort_measures = dax.split("// M32:", maxsplit=1)[1]
        self.assertIn("[Cohort Active Customers]", cohort_measures)
        self.assertIn("[Cohort Size]", cohort_measures)
        self.assertIn("[Cohort Retention %]", cohort_measures)
        self.assertIn("'Cohort Grid'[Cohort Month]", cohort_measures)
        self.assertIn("'Cohort Grid'[Cohort Age Months]", cohort_measures)
        self.assertIn("COALESCE", cohort_measures)
        self.assertIn("TREATAS(CohortAges", cohort_measures)

        cohort_size = cohort_measures.split("// M33:", maxsplit=1)[1].split(
            "// M34:", maxsplit=1
        )[0]
        self.assertIn("'mart_customers'[purchase_cohort_month]", cohort_size)
        self.assertIn("TREATAS(CohortMonths", cohort_size)
        self.assertNotIn("'mart_customers'[cohort_month]", cohort_size)
        self.assertNotIn("'mart_sales'[cohort_age_months] = 0", cohort_size)

    def test_customers_matrix_uses_complete_cohort_grid_axes(self) -> None:
        pbix = POWERBI / "ecommerce_dashboard.pbix"

        with zipfile.ZipFile(pbix) as archive:
            layout = json.loads(archive.read("Report/Layout").decode("utf-16-le"))

        customers = next(page for page in layout["sections"] if page["displayName"] == "Customers")
        matrix = next(
            visual
            for visual in customers["visualContainers"]
            if json.loads(visual["config"])["singleVisual"]["visualType"] == "pivotTable"
        )
        query = json.dumps(
            json.loads(matrix["config"])["singleVisual"]["prototypeQuery"]
        )
        self.assertIn("Cohort Grid", query)
        self.assertIn("Cohort Month", query)
        self.assertIn("Cohort Age Months", query)
        self.assertNotIn("mart_sales.cohort_age_months", query)

    def test_mixed_scale_report_visuals_use_secondary_axes(self) -> None:
        with zipfile.ZipFile(POWERBI / "ecommerce_dashboard.pbix") as archive:
            layout = json.loads(archive.read("Report/Layout").decode("utf-16-le"))

        expected = {
            "Sales Analysis": (
                "KPI Measures.Net Revenue",
                "KPI Measures.Orders",
            ),
            "Marketing & Operations": (
                "KPI Measures.Revenue by Channel",
                "KPI Measures.Orders by Channel",
            ),
        }

        for page_name, (revenue_ref, orders_ref) in expected.items():
            page = next(
                page for page in layout["sections"] if page["displayName"] == page_name
            )
            visuals = [
                json.loads(container["config"])["singleVisual"]
                for container in page["visualContainers"]
            ]
            visual = next(
                candidate
                for candidate in visuals
                if revenue_ref
                in [
                    projection["queryRef"]
                    for projection in candidate.get("projections", {}).get("Y", [])
                ]
            )

            self.assertEqual("lineClusteredColumnComboChart", visual["visualType"])
            self.assertEqual(
                [revenue_ref],
                [projection["queryRef"] for projection in visual["projections"]["Y"]],
            )
            self.assertEqual(
                [orders_ref],
                [projection["queryRef"] for projection in visual["projections"]["Y2"]],
            )


if __name__ == "__main__":
    unittest.main()
