#!/usr/bin/env python3
"""Run Python unittest suite and emit a JUnit XML report for CI aggregation."""

import argparse
import sys
import time
import unittest
from pathlib import Path
from xml.etree import ElementTree as ET


class RecordingTestResult(unittest.TextTestResult):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.records = []
        self._start_times = {}

    def startTest(self, test):
        self._start_times[test.id()] = time.monotonic()
        super().startTest(test)

    def _elapsed(self, test) -> float:
        started = self._start_times.get(test.id(), time.monotonic())
        return round(max(0.0, time.monotonic() - started), 4)

    def addSuccess(self, test):
        super().addSuccess(test)
        self.records.append(("passed", test, ""))

    def addFailure(self, test, err):
        super().addFailure(test, err)
        self.records.append(("failed", test, self._exc_info_to_string(err, test)))

    def addError(self, test, err):
        super().addError(test, err)
        self.records.append(("error", test, self._exc_info_to_string(err, test)))

    def addSkip(self, test, reason):
        super().addSkip(test, reason)
        self.records.append(("skipped", test, reason))


def write_junit_xml(out_path: Path, result: RecordingTestResult, duration_s: float) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    failures = sum(1 for st, _, _ in result.records if st == "failed")
    errors = sum(1 for st, _, _ in result.records if st == "error")
    skipped = sum(1 for st, _, _ in result.records if st == "skipped")

    suite_el = ET.Element(
        "testsuite",
        attrib={
            "name": "backend-unittest",
            "tests": str(len(result.records)),
            "failures": str(failures),
            "errors": str(errors),
            "skipped": str(skipped),
            "time": f"{duration_s:.3f}",
        },
    )
    for st, test, detail in result.records:
        tc_el = ET.SubElement(
            suite_el,
            "testcase",
            attrib={
                "classname": test.__class__.__module__ + "." + test.__class__.__name__,
                "name": getattr(test, "_testMethodName", test.id()),
                "time": f"{result._elapsed(test):.3f}",
            },
        )
        if st == "failed":
            el = ET.SubElement(tc_el, "failure", attrib={"message": "Assertion failed"})
            el.text = detail
        elif st == "error":
            el = ET.SubElement(tc_el, "error", attrib={"message": "Test error"})
            el.text = detail
        elif st == "skipped":
            el = ET.SubElement(tc_el, "skipped", attrib={"message": str(detail)})

    ET.ElementTree(suite_el).write(out_path, encoding="utf-8", xml_declaration=True)


def main() -> int:
    parser = argparse.ArgumentParser(description="Discover backend tests and write JUnit XML.")
    parser.add_argument("--start-dir", default=".", help="Test discovery directory")
    parser.add_argument("--pattern", default="test_*.py", help="Test file glob")
    parser.add_argument("--junit-xml", required=True, help="Output JUnit XML file path")
    args = parser.parse_args()

    loader = unittest.TestLoader()
    suite = loader.discover(start_dir=args.start_dir, pattern=args.pattern)
    runner = unittest.TextTestRunner(verbosity=2, resultclass=RecordingTestResult)

    started = time.monotonic()
    res = runner.run(suite)
    elapsed = time.monotonic() - started
    write_junit_xml(Path(args.junit_xml), res, elapsed)
    return 0 if res.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
