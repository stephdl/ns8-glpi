#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import unittest

from helper import run_script  # sets the import path of glpi_agents, so it stays first

DUMP = "bin/module-dump-state"
CONFIGURED = {"TRAEFIK_HOST": "glpi.example.org"}
OLD_DUMP = {"glpi.sql": "-- dump of an older backup\n"}
MARIADB_ACTIVE = "exit 0"
MARIADB_STOPPED = "exit 3"
GOOD_DUMP = 'echo "-- fresh dump"'
# A full disk or a killed container stops mariadb-dump after part of the output
HALF_DUMP = 'echo "-- half a dump"; exit 2'


class BackupDumpTest(unittest.TestCase):
    def assert_failed_and_clean(self, result):
        self.assertNotEqual(result.code, 0)
        self.assertIn("[ERROR]", result.stderr)
        self.assertEqual(result.files, {})

    def test_configured_instance_is_dumped(self):
        result = run_script(DUMP, CONFIGURED, fakes={"systemctl": MARIADB_ACTIVE, "podman": GOOD_DUMP})
        self.assertEqual(result.code, 0)
        self.assertEqual(result.files, {"glpi.sql": "-- fresh dump\n"})

    def test_stopped_mariadb_fails_the_backup(self):
        result = run_script(DUMP, CONFIGURED, OLD_DUMP, {"systemctl": MARIADB_STOPPED, "podman": GOOD_DUMP})
        self.assert_failed_and_clean(result)
        self.assertIn("MariaDB is not running", result.stderr)
        self.assertNotIn("podman", " ".join(result.calls))

    def test_failed_dump_leaves_no_file(self):
        result = run_script(DUMP, CONFIGURED, OLD_DUMP, {"systemctl": MARIADB_ACTIVE, "podman": HALF_DUMP})
        self.assert_failed_and_clean(result)
        self.assertIn("dump of the GLPI database failed", result.stderr)

    def test_never_configured_instance_has_no_dump(self):
        result = run_script(DUMP, {}, OLD_DUMP, {"systemctl": MARIADB_ACTIVE, "podman": GOOD_DUMP})
        self.assertEqual(result.code, 0)
        self.assertEqual(result.files, {})
        self.assertEqual(result.calls, [])


if __name__ == "__main__":
    unittest.main()
