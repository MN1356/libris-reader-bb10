#!/usr/bin/env python3
"""Host-side guard checks for Libris BB10 (i18n parity, TLS safety, repo slug, XML, QML)."""
import glob
import os
import re
import sys
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(ROOT)


def check_qstr_parity():
    qstr_rx = re.compile(r'qsTr\(\s*"((?:[^"\\]|\\.)*)"\s*\)')
    qml_strings = set()
    for fn in glob.glob("assets/*.qml"):
        with open(fn, encoding="utf-8", errors="replace") as f:
            for m in qstr_rx.finditer(f.read()):
                qml_strings.add(m.group(1))
    with open("src/AppTranslator.cpp", encoding="utf-8", errors="replace") as f:
        tr_text = f.read()
    missing = sorted(s for s in qml_strings if f'"{s}"' not in tr_text)
    if missing:
        print(f"FAIL i18n: {len(missing)} qsTr strings missing from AppTranslator.cpp:")
        for s in missing[:10]:
            print(" ", repr(s))
        return False
    print(f"OK i18n: {len(qml_strings)} QML qsTr strings verified in AppTranslator.cpp")
    return True


def check_tls_and_slug():
    bad_tls = re.compile(r'ignoreSslErrors|SSL_VERIFY_NONE|VerifyNone')
    bad_slug = re.compile(r'MN1356/Libris-bb10')
    errors = []
    for folder in ("src", "assets", ".github"):
        if not os.path.exists(folder):
            continue
        for root, _, files in os.walk(folder):
            for name in files:
                if not name.endswith((".cpp", ".hpp", ".h", ".qml", ".yml", ".yaml", ".sh")):
                    continue
                path = os.path.join(root, name)
                with open(path, encoding="utf-8", errors="replace") as f:
                    for ln, line in enumerate(f, 1):
                        if bad_tls.search(line):
                            errors.append(f"TLS regression in {path}:{ln}: {line.strip()}")
                        if bad_slug.search(line):
                            errors.append(f"Old slug in {path}:{ln}: {line.strip()}")
    if errors:
        for e in errors:
            print("FAIL:", e)
        return False
    print("OK security & slug: no TLS bypass or old MN1356/Libris-bb10 references")
    return True


def check_bar_descriptor():
    try:
        tree = ET.parse("bar-descriptor.xml")
        root = tree.getroot()
    except ET.ParseError as e:
        print(f"FAIL bar-descriptor.xml invalid XML: {e}")
        return False
    ver = ""
    bid = ""
    for elem in root.iter():
        tag = elem.tag.split("}")[-1]
        if tag == "versionNumber" and elem.text:
            ver = elem.text.strip()
        elif tag == "buildId" and elem.text:
            bid = elem.text.strip()
    if not re.match(r"^\d+\.\d+\.\d+$", ver) or not bid.isdigit():
        print(f"FAIL bar-descriptor.xml version/buildId invalid: version={ver!r}, buildId={bid!r}")
        return False
    print(f"OK bar-descriptor.xml: valid XML (version {ver}.{bid})")
    return True


def _strip_comments_and_strings(src):
    out = []
    i, n = 0, len(src)
    prev_non_ws = ""
    while i < n:
        ch = src[i]
        nxt = src[i + 1] if i + 1 < n else ""
        if ch == "/" and nxt == "/":
            while i < n and src[i] != "\n":
                i += 1
        elif ch == "/" and nxt == "*":
            i += 2
            while i + 1 < n and not (src[i] == "*" and src[i + 1] == "/"):
                if src[i] == "\n":
                    out.append("\n")
                i += 1
            i += 2
        elif ch == "/" and prev_non_ws in ("", "(", "=", ",", ":", "[", "!", "&", "|", "?", ";", "{", "\n"):
            out.append(" ")
            i += 1
            in_cls = False
            while i < n and src[i] != "\n":
                if src[i] == "\\" and i + 1 < n:
                    i += 2
                    continue
                if src[i] == "[":
                    in_cls = True
                elif src[i] == "]":
                    in_cls = False
                elif src[i] == "/" and not in_cls:
                    i += 1
                    break
                i += 1
            prev_non_ws = ")"
        elif ch in ('"', "'"):
            quote = ch
            out.append(" ")
            i += 1
            while i < n and src[i] != quote:
                if src[i] == "\\" and i + 1 < n:
                    i += 2
                else:
                    if src[i] == "\n":
                        out.append("\n")
                    i += 1
            i += 1
            prev_non_ws = ")"
        else:
            out.append(ch)
            if not ch.isspace() or ch == "\n":
                prev_non_ws = ch
            i += 1
    return "".join(out)


def check_qml_files():
    qml_files = sorted(glob.glob("assets/*.qml"))
    fn_rx = re.compile(r"\bfunction\s+([A-Za-z_$][A-Za-z0-9_$]*)\s*\(")
    for path in qml_files:
        with open(path, encoding="utf-8", errors="replace") as f:
            stripped = _strip_comments_and_strings(f.read())
        depth = 0
        scope_fns = [set()]
        for ln, line in enumerate(stripped.splitlines(), 1):
            for m in fn_rx.finditer(line):
                name = m.group(1)
                if name in scope_fns[-1]:
                    print(f"FAIL QML duplicate function '{name}' in same scope at {path}:{ln}")
                    return False
                scope_fns[-1].add(name)
            for ch in line:
                if ch == "{":
                    depth += 1
                    scope_fns.append(set())
                elif ch == "}":
                    depth -= 1
                    if depth < 0:
                        print(f"FAIL QML unmatched '}}' at {path}:{ln}")
                        return False
                    scope_fns.pop()
        if depth != 0:
            print(f"FAIL QML unclosed '{{' (depth={depth}) in {path}")
            return False
    print(f"OK QML syntax: {len(qml_files)} files balanced braces & no duplicate scope functions")
    return True


if __name__ == "__main__":
    ok = (
        check_qstr_parity()
        and check_tls_and_slug()
        and check_bar_descriptor()
        and check_qml_files()
    )
    sys.exit(0 if ok else 1)
