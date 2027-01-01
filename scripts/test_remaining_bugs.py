#!/usr/bin/env python3
"""Run native Qt 4.8 regression tests without BB10 Cascades."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
qmake = os.environ.get("QMAKE", "qmake")
if not shutil.which(qmake):
    raise SystemExit("Qt 4.8 qmake not available; set QMAKE to its executable")
qt_version = subprocess.check_output([qmake, "-query", "QT_VERSION"], universal_newlines=True).strip()
if not qt_version.startswith("4.8."):
    raise SystemExit("Native Qt 4.8 required; found " + qt_version)
with tempfile.TemporaryDirectory(prefix="libris-regression-") as tmp:
    path = Path(tmp)
    shutil.copy(str(root / "tests/remaining_bugs.cpp"), str(path / "remaining_bugs.cpp"))
    source = (root / "src/OpdsManager.cpp").read_text(encoding="utf-8")
    start = source.index("static bool isAllowedHttpUrl(")
    end = source.index("OpdsManager::OpdsManager(", start)
    (path / "opds_origin_under_test.hpp").write_text(source[start:end], encoding="utf-8")
    src = root / "src"
    (path / "regression.pro").write_text(
        'QT += core gui network\nCONFIG += console\nCONFIG -= app_bundle\n'
        'TEMPLATE = app\nTARGET = regression\n'
        'INCLUDEPATH += "{src}"\n'
        'SOURCES += remaining_bugs.cpp "{fb2}" "{pugixml}"\n'.format(
            src=src, fb2=src / "Fb2Parser.cpp", pugixml=src / "pugixml.cpp"
        )
    )
    subprocess.run([qmake, "regression.pro"], cwd=str(path), check=True)
    subprocess.run(["make", "-j2"], cwd=str(path), check=True)
    subprocess.run([str(path / "regression")], cwd=str(path), check=True)
