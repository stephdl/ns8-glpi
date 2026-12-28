#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import os
import unittest

from helper import IMAGEROOT, run_python, run_step

DOMAIN = "ldap.example.org"
APPLY = ("run_helper", "runagent", "glpi-apply-config")


class DomainValidationTest(unittest.TestCase):
    def step(self, domain, saved="", domains=()):
        return run_step("configure-module", "03user_domain_validation", {"user_domain": domain},
                        {"USER_DOMAIN": saved}, domains=domains)

    def test_unknown_domain_is_refused(self):
        for saved in ("", "other.example.org"):
            with self.subTest(saved=saved):
                result = self.step(DOMAIN, saved)
                self.assertEqual(result.code, 2)
                self.assertEqual(result.output[0]["error"], "user_domain_not_found")

    def test_domain_of_the_cluster_is_accepted(self):
        self.assertEqual(self.step(DOMAIN, domains=[DOMAIN]).code, 0)

    def test_saved_domain_is_accepted_when_it_is_gone(self):
        self.assertEqual(self.step(DOMAIN, saved=DOMAIN).code, 0)


class BindTest(unittest.TestCase):
    def binds(self, domain, domains=()):
        result = run_step("configure-module", "30bind_user_domains", None, {"USER_DOMAIN": domain}, domains=domains)
        self.assertEqual(result.code, 0)
        return [call[1] for call in result.calls if call[0] == "bind_user_domains"]

    def test_domain_of_the_cluster_is_bound(self):
        self.assertEqual(self.binds(DOMAIN, [DOMAIN]), [[DOMAIN]])

    def test_no_domain_releases_the_old_one(self):
        self.assertEqual(self.binds(""), [[]])

    def test_missing_domain_does_not_fail_the_action(self):
        self.assertEqual(self.binds(DOMAIN), [])


class DomainEventTest(unittest.TestCase):
    def handle(self, event, saved=DOMAIN, **kwargs):
        result = run_python(os.path.join(IMAGEROOT, "bin", "glpi-domain-changed"), event, {"USER_DOMAIN": saved},
                            **kwargs)
        self.assertEqual(result.code, 0)
        return result.calls

    def test_domain_that_comes_back_is_bound_and_applied(self):
        calls = self.handle({"domain": DOMAIN, "node": 1}, domains=[DOMAIN])
        self.assertEqual(calls, [("bind_user_domains", [DOMAIN]), APPLY])

    def test_bound_domain_is_not_bound_again(self):
        # A bind makes the providers send the event again: it would never end
        calls = self.handle({"domains": [DOMAIN]}, domains=[DOMAIN], bound_domains=[DOMAIN])
        self.assertEqual(calls, [APPLY])

    def test_domain_that_goes_away_is_applied_without_a_bind(self):
        self.assertEqual(self.handle({"domain": DOMAIN}), [APPLY])

    def test_other_domain_is_ignored(self):
        self.assertEqual(self.handle({"domain": "other.example.org"}, domains=[DOMAIN]), [])

    def test_instance_without_domain_ignores_every_event(self):
        self.assertEqual(self.handle({"domain": ""}, saved=""), [])


if __name__ == "__main__":
    unittest.main()
