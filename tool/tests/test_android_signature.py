import sys
from pathlib import Path
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from verify_android_signature import verify_certificate


class AndroidReleaseCertificateTests(unittest.TestCase):
    fingerprint = "a" * 64

    def test_sdk37_v3_signer_format_is_accepted(self):
        verify_certificate("V3.0 Signer: certificate SHA-256 digest: " + self.fingerprint,
                           self.fingerprint + "\n")

    def test_legacy_signer_format_is_accepted(self):
        verify_certificate("Signer #1 certificate SHA-256 digest: " + self.fingerprint.upper(),
                           self.fingerprint)

    def test_different_signing_identity_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "permanent release identity"):
            verify_certificate("V3.0 Signer: certificate SHA-256 digest: " + "b" * 64, self.fingerprint)

    def test_missing_certificate_is_rejected(self):
        with self.assertRaises(ValueError):
            verify_certificate("Number of signers: 0", self.fingerprint)

    def test_public_key_digest_does_not_substitute_for_certificate_digest(self):
        with self.assertRaises(ValueError):
            verify_certificate("V3.0 Signer: public key SHA-256 digest: " + self.fingerprint, self.fingerprint)

    def test_invalid_fingerprint_pin_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "Invalid pinned"):
            verify_certificate("", "not-a-sha256")


if __name__ == "__main__":
    unittest.main()
