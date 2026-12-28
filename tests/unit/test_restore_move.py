#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import unittest

from helper import run_script, run_step  # sets the import path of glpi_agents, so it stays first

HOST = "glpi.example.org"
SAVED = {
    "TRAEFIK_HOST": HOST,
    "TRAEFIK_LETS_ENCRYPT": "True",
    "USER_DOMAIN": "gone.example.org",
    "ADMIN_GROUP": "domain admins",
    "LDAP_SYNC": "True",
    "MAIL_FROM": "",
    "GLPI_LANGUAGE": "en_GB",
}


def configure_requests(result):
    return [call for call in result.calls if call[0] == "tasks.run" and call[2] == "configure-module"]


class RestoreMoveTest(unittest.TestCase):
    def assert_configured_as_its_source(self, result):
        self.assertEqual(result.code, 0)
        requests = configure_requests(result)
        self.assertEqual(len(requests), 1)
        data = requests[0][3]
        self.assertEqual(data["host"], HOST)
        # Never a certificate: a refused one would fail the copy
        self.assertIs(data["lets_encrypt"], False)
        # Kept even when the domain is not in the cluster
        self.assertEqual(data["user_domain"], "gone.example.org")
        self.assertEqual(data["admin_group"], "domain admins")
        self.assertIs(data["ldap_sync"], True)

    def test_restore_is_an_identical_copy(self):
        result = run_step("restore-module", "50configure", {"environment": SAVED}, {"AGENT_ID": "module/glpi2"})
        self.assert_configured_as_its_source(result)

    def test_clone_and_move_are_identical_copies(self):
        env = dict(SAVED, AGENT_ID="module/glpi2")
        for replace in (False, True):
            with self.subTest(replace=replace):
                result = run_step("clone-module", "50configure", {"replace": replace}, env)
                self.assert_configured_as_its_source(result)

    def test_clone_of_a_never_configured_instance_is_not_configured(self):
        result = run_step("clone-module", "50configure", {"replace": False}, {"AGENT_ID": "module/glpi2"})
        self.assertEqual(result.code, 0)
        self.assertEqual(result.calls, [])

    def test_never_configured_backup_sets_nothing(self):
        result = run_step("restore-module", "06copyenv", {"environment": {}})
        self.assertEqual(result.code, 0)
        self.assertEqual([call for call in result.calls if call[0] == "set_env"], [])

    def test_never_configured_backup_loads_no_database(self):
        result = run_script("actions/restore-module/40restore_database", fakes={"podman": "exit 0"})
        self.assertEqual(result.code, 0)
        self.assertEqual(result.calls, [])

    def test_never_configured_backup_is_not_configured(self):
        result = run_step("restore-module", "50configure", {"environment": {}}, {"AGENT_ID": "module/glpi2"})
        self.assertEqual(result.code, 0)
        self.assertEqual(result.calls, [])

    def test_backup_without_dump_fails(self):
        result = run_script(
            "actions/restore-module/40restore_database", {"TRAEFIK_HOST": HOST}, fakes={"podman": "exit 0"}
        )
        self.assertNotEqual(result.code, 0)
        self.assertIn("The backup has no database dump", result.stderr)
        self.assertEqual(result.calls, [])

    def test_configured_backup_without_agent_settings_stays_unmanaged(self):
        result = run_step("restore-module", "06copyenv", {"environment": SAVED})
        self.assertEqual(result.code, 0)
        self.assertIn(("set_env", "TRAEFIK_HOST", HOST), result.calls)
        self.assertIn(("set_env", "INVENTORY", "unmanaged"), result.calls)
        self.assertIn(("set_env", "DEPLOY", "unmanaged"), result.calls)


if __name__ == "__main__":
    unittest.main()
