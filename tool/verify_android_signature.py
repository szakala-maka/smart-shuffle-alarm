"""Check apksigner's public certificate report against the release identity."""
from pathlib import Path
import re
import sys


def verify_certificate(report, expected):
    expected = expected.strip().lower()
    if not re.fullmatch(r"[0-9a-f]{64}", expected):
        raise ValueError("Invalid pinned release certificate fingerprint")
    # SDK37 labels v3 signers differently from earlier build-tools versions.
    certificates = {digest.lower() for digest in re.findall(
        r"certificate SHA-256 digest:\s*([0-9a-f]{64})\s*$", report, re.I | re.M)}
    if certificates != {expected}:
        raise ValueError("APK certificate does not match the permanent release identity")


if __name__ == "__main__":
    verify_certificate(Path(sys.argv[1]).read_text(), Path(sys.argv[2]).read_text())
    print("APK certificate matches the pinned permanent release identity.")
