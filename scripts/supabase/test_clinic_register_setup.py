import hashlib
import unittest

from clinic_register_setup import INSTALLED, REQUIRED, SQL_PATH, install, transaction


class ClinicRegisterSetupTest(unittest.TestCase):
    def setUp(self):
        self.sql = SQL_PATH.read_text()
        self.digest = hashlib.sha256(self.sql.encode()).hexdigest()
        self.before = dict.fromkeys(REQUIRED, True)
        self.before.update(dict.fromkeys(INSTALLED, False))
        self.before.update(beta_policy={"admissions_enabled": False, "enforcement_enabled": False},
                           permission_enforcement=False)

    def test_wrong_digest_performs_no_requests(self):
        def rejected(sql):
            self.fail("Digest rejection must precede any request")
        with self.assertRaises(ValueError):
            install("wrong", rejected)

    def test_partial_install_never_writes(self):
        before = dict(self.before, register_table=True)
        calls = []
        def read(sql):
            calls.append(sql)
            return [before]
        with self.assertRaises(ValueError):
            install(self.digest, read)
        self.assertEqual(len(calls), 1)

    def test_install_wraps_invariants_and_verifies_metadata(self):
        calls = []
        after = dict(self.before, **dict.fromkeys(INSTALLED, True))
        def read(sql):
            calls.append(sql)
            return [after if len(calls) == 3 else self.before]
        result = install(self.digest, read)
        self.assertTrue(result["installed"])
        self.assertIn("begin isolation level repeatable read;", calls[1])
        self.assertIn("clinic_register_install_invariants_changed", calls[1])
        self.assertTrue(calls[1].strip().endswith("commit;"))

    def test_active_beta_is_rejected(self):
        before = dict(self.before, beta_policy={"admissions_enabled": True, "enforcement_enabled": True})
        with self.assertRaises(ValueError):
            install(self.digest, lambda sql: [before])

    def test_exact_installed_candidate_is_idempotent(self):
        before = dict(self.before, **dict.fromkeys(INSTALLED, True))
        calls = []
        def read(sql):
            calls.append(sql)
            if len(calls) == 1:
                return [before]
            return [{"marker": f"candidate-sha256:{self.digest}"}]
        self.assertTrue(install(self.digest, read)["already_installed"])
        self.assertEqual(len(calls), 2)

    def test_transaction_rejects_modified_sql(self):
        with self.assertRaises(ValueError):
            transaction(self.sql + "\n", self.digest)


if __name__ == "__main__":
    unittest.main()
