"""Verify the Appium test catalog contains >= 300 unique cases and builds a valid .xlsx workbook."""

from pathlib import Path
import sys
import zipfile
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from generate_test_catalog_excel import build_test_catalog, generate_excel_report  # noqa: E402


def test_catalog_contains_at_least_300_unique_cases():
    cases = build_test_catalog()
    assert len(cases) >= 300, f"Expected >= 300 cases, got {len(cases)}"
    ids = [c["id"] for c in cases]
    assert len(ids) == len(set(ids)), "Duplicate Test IDs detected"
    titles = [c["title"] for c in cases]
    assert len(titles) == len(set(titles)), "Duplicate Test Scenario Titles detected"


def test_excel_report_contains_summary_and_all_test_cases(tmp_path):
    xlsx_path, cases = generate_excel_report(tmp_path / "appium_test_report.xlsx")
    assert xlsx_path.is_file()
    with zipfile.ZipFile(xlsx_path, "r") as zf:
        wb_xml = ET.fromstring(zf.read("xl/workbook.xml"))
        ns = {"s": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}
        sheet_names = [el.attrib["name"] for el in wb_xml.findall(".//s:sheet", ns)]
        assert sheet_names == ["Test Summary", "Test Cases (300+)", "Module Breakdown"]

        tc_sheet = ET.fromstring(zf.read("xl/worksheets/sheet2.xml"))
        rows = tc_sheet.findall(".//s:sheetData/s:row", ns)
        assert len(rows) == len(cases) + 1  # Header + all test cases
