#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import contextlib
import io
import os
import tempfile
import unittest

import helper  # noqa: F401  sets the import path of the module packages, so it stays first
import glpi_timezone

TZDATA = """# version 2025b
Z Etc/UTC 0 - UTC
Z Europe/Paris 0:9:21 - LMT 1891 Mar 16
Z America/New_York -4:56:2 - LMT 1883 N 18 17u
Z Asia/Kolkata 5:53:28 - LMT 1854 Jun 28
R E 1981 ma - Mar lSu 1u 1 S
L Etc/UTC UTC
L America/New_York US/Eastern
L Asia/Kolkata Asia/Calcutta
L US/Eastern Old/Chain
"""


class TimezoneTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = tmp.name
        self.zoneinfo = os.path.join(self.root, "usr", "share", "zoneinfo")
        self.etc = os.path.join(self.root, "etc")
        os.makedirs(self.etc)
        for name in ("Etc/UTC", "Europe/Paris", "America/New_York", "Asia/Kolkata", "US/Eastern", "Asia/Calcutta", "Foo/Bar"):
            path = os.path.join(self.zoneinfo, name)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "wb") as zone:
                zone.write(b"TZif")
        with open(os.path.join(self.zoneinfo, "tzdata.zi"), "w") as table:
            table.write(TZDATA)
        self.localtime = os.path.join(self.etc, "localtime")

    def link_to(self, name):
        # Relative, as systemd and the distributions write it
        os.symlink(os.path.join("..", "usr", "share", "zoneinfo", name), self.localtime)

    def zone(self):
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            zone = glpi_timezone.node_timezone(self.localtime, self.zoneinfo)
        return zone, err.getvalue()

    def test_normal_zone(self):
        self.link_to("Europe/Paris")
        self.assertEqual(self.zone(), ("Europe/Paris", ""))

    def test_absolute_link(self):
        os.symlink(os.path.join(self.zoneinfo, "Europe/Paris"), self.localtime)
        self.assertEqual(self.zone(), ("Europe/Paris", ""))

    def test_utc_is_not_a_fallback(self):
        self.link_to("Etc/UTC")
        self.assertEqual(self.zone(), ("Etc/UTC", ""))

    def test_old_name_follows_its_link(self):
        self.link_to("US/Eastern")
        self.assertEqual(self.zone(), ("America/New_York", ""))
        os.unlink(self.localtime)
        self.link_to("Asia/Calcutta")
        self.assertEqual(self.zone(), ("Asia/Kolkata", ""))

    def test_link_to_a_link(self):
        self.link_to("Old/Chain")
        self.assertEqual(self.zone(), ("America/New_York", ""))

    def test_unknown_name_gives_utc(self):
        self.link_to("Foo/Bar")
        zone, err = self.zone()
        self.assertEqual(zone, "UTC")
        self.assertIn("Foo/Bar", err)

    def test_plain_file_gives_utc(self):
        with open(self.localtime, "wb") as zone:
            zone.write(b"TZif")
        zone, err = self.zone()
        self.assertEqual(zone, "UTC")
        self.assertIn("not a link", err)

    def test_link_out_of_zoneinfo_gives_utc(self):
        os.symlink(os.path.join(self.root, "elsewhere", "Europe", "Paris"), self.localtime)
        zone, err = self.zone()
        self.assertEqual(zone, "UTC")
        self.assertIn("does not point into", err)

    def test_missing_localtime_gives_utc(self):
        zone, err = self.zone()
        self.assertEqual(zone, "UTC")
        self.assertTrue(err.startswith("<4>"))

    def test_missing_tzdata_gives_utc(self):
        os.unlink(os.path.join(self.zoneinfo, "tzdata.zi"))
        self.link_to("Europe/Paris")
        zone, err = self.zone()
        self.assertEqual(zone, "UTC")
        self.assertIn("tzdata.zi", err)


if __name__ == "__main__":
    unittest.main()
