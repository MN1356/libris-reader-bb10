#!/usr/bin/env python3
"""Integration test for the WiFi Drop >256 KiB clip regression on a running device."""
import argparse
import getpass
import json
import urllib.parse
import urllib.request

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("server_url", help="WiFi Drop URL shown in Libris")
args = parser.parse_args()
pin = getpass.getpass("WiFi Drop PIN: ")
payload = urllib.parse.urlencode({"title": "Libris regression clip", "body": "a" * (350 * 1024)}).encode("ascii")
url = args.server_url.rstrip("/") + "/api/clip"
request = urllib.request.Request(url, data=payload, headers={
    "X-Libris-Pin": pin,
    "Content-Type": "application/x-www-form-urlencoded",
})
with urllib.request.urlopen(request, timeout=15) as response:
    result = json.load(response)
    if response.status != 200 or not result.get("success"):
        raise SystemExit("FAIL: clip did not succeed")
print("PASS: WiFi Drop accepted %d-byte /api/clip request" % len(payload))
