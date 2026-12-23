#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import unittest
from unittest import mock

from helper import run_step  # sets the import path of glpi_agents, so it stays first
import glpi_agents

STRONG = "Str0ng!pass"
MINIMUM = "Str0ng!a"


HOST = "glpi.example.org"


def host_step(host, env=None, route=None, route_in_use=False):
    return run_step("configure-module", "01Hostname_validation", {"host": host}, env, route=route,
                    route_in_use=route_in_use)


class HostnameValidationTest(unittest.TestCase):
    def assert_refused(self, result):
        self.assertEqual(result.code, 2)
        self.assertEqual(result.output, [{"field": "host", "parameter": "host", "value": HOST,
                                          "error": "domain_already_used_in_traefik"}])
        self.assertIn(("set_status", "validation-failed"), result.calls)

    def assert_accepted(self, result):
        self.assertEqual(result.code, 0)
        self.assertNotIn(("set_status", "validation-failed"), result.calls)

    def test_free_host_is_accepted(self):
        self.assert_accepted(host_step(HOST))

    def test_host_already_owned_is_accepted(self):
        # Its own route answers for the host, so Traefik says it is in use
        result = host_step(HOST, {"TRAEFIK_HOST": HOST}, route={"host": HOST}, route_in_use=True)
        self.assert_accepted(result)

    def test_host_of_another_application_is_refused_on_first_setup(self):
        self.assert_refused(host_step(HOST, route_in_use=True))

    def test_host_of_another_application_is_refused_when_another_host_is_saved(self):
        result = host_step(HOST, {"TRAEFIK_HOST": "old.example.org"}, route={"host": "old.example.org"},
                           route_in_use=True)
        self.assert_refused(result)

    def test_restored_instance_keeps_the_host_of_its_source(self):
        # The source still has its route, the restored instance has none yet
        result = host_step(HOST, {"TRAEFIK_HOST": HOST}, route_in_use=True)
        self.assert_accepted(result)


def password_step(stdin, env=None, files=None):
    return run_step("configure-module", "02admin_password_validation", stdin, env, files)


class AdminPasswordTest(unittest.TestCase):
    def assert_refused(self, result, error):
        self.assertEqual(result.code, 2)
        self.assertEqual(result.output[0]["error"], error)
        self.assertIn(("set_status", "validation-failed"), result.calls)

    def assert_accepted(self, result):
        self.assertEqual(result.code, 0)
        self.assertNotIn(("set_status", "validation-failed"), result.calls)

    def test_missing_password_is_refused_on_first_setup(self):
        self.assert_refused(password_step({}), "admin_password_required")

    def test_missing_password_is_accepted_when_already_set(self):
        self.assert_accepted(password_step({}, env={"ADMIN_PASSWORD_SET": "True"}))

    def test_missing_password_is_accepted_when_one_is_pending(self):
        self.assert_accepted(password_step({}, files={"secrets/admin_password": "x"}))

    def test_each_weak_password_breaks_one_rule(self):
        weak = {
            "length": "Sh0rt!a",
            "lower case": "STR0NG!PASS",
            "upper case": "str0ng!pass",
            "digit": "Strong!pass",
            "symbol": "Str0ngpass1",
        }
        for rule, password in weak.items():
            with self.subTest(rule=rule):
                self.assert_refused(password_step({"admin_password": password}), "admin_password_too_weak")

    def test_strong_password_is_accepted(self):
        self.assert_accepted(password_step({"admin_password": STRONG}))

    def test_password_of_the_minimum_length_is_accepted(self):
        self.assertEqual(len(MINIMUM), 8)
        self.assert_accepted(password_step({"admin_password": MINIMUM}))


def agents_step(stdin, env=None):
    return run_step("configure-module", "04agents_validation", stdin, env)


class AgentsValidationTest(unittest.TestCase):
    def assert_refused(self, result, error):
        self.assertEqual(result.code, 2)
        self.assertEqual(result.output[0]["error"], error)
        self.assertEqual(result.output[0]["field"], "deploy")
        self.assertIn(("set_status", "validation-failed"), result.calls)

    def assert_accepted(self, result):
        self.assertEqual(result.code, 0)
        self.assertNotIn(("set_status", "validation-failed"), result.calls)

    def test_deploy_without_inventory_is_refused(self):
        result = agents_step({"deploy": "enabled", "inventory": "disabled", "inventory_auth": "basic_auth"})
        self.assert_refused(result, "deploy_requires_inventory")

    def test_deploy_without_authentication_is_refused(self):
        result = agents_step({"deploy": "enabled", "inventory": "enabled", "inventory_auth": "none"})
        self.assert_refused(result, "deploy_requires_authentication")

    def test_valid_deploy_is_accepted(self):
        result = agents_step({"deploy": "enabled", "inventory": "enabled", "inventory_auth": "client_credentials"})
        self.assert_accepted(result)

    def test_basic_authentication_is_accepted(self):
        result = agents_step({"deploy": "enabled", "inventory": "enabled", "inventory_auth": "basic_auth"})
        self.assert_accepted(result)

    def test_unmanaged_deploy_needs_nothing(self):
        # The default of an older instance: the admin set the deploy in GLPI
        result = agents_step({"deploy": "unmanaged", "inventory": "disabled", "inventory_auth": "none"})
        self.assert_accepted(result)

    def test_deploy_off_needs_nothing(self):
        result = agents_step({"deploy": "disabled", "inventory": "disabled", "inventory_auth": "none"})
        self.assert_accepted(result)

    def test_missing_fields_use_the_saved_values(self):
        saved = {"TRAEFIK_HOST": "glpi.example.org", "INVENTORY": "disabled", "INVENTORY_AUTH": "basic_auth"}
        self.assert_refused(agents_step({"deploy": "enabled"}, saved), "deploy_requires_inventory")
        saved = {"TRAEFIK_HOST": "glpi.example.org", "INVENTORY": "enabled", "INVENTORY_AUTH": "none"}
        self.assert_refused(agents_step({"deploy": "enabled"}, saved), "deploy_requires_authentication")

    def test_missing_deploy_uses_the_saved_value(self):
        saved = {"TRAEFIK_HOST": "glpi.example.org", "DEPLOY": "enabled", "INVENTORY": "disabled"}
        self.assert_refused(agents_step({}, saved), "deploy_requires_inventory")

    def test_unmanaged_inventory_follows_the_state_of_glpi(self):
        cases = [
            ({"inventory_enabled": False, "auth_required": "basic_auth"}, "deploy_requires_inventory"),
            ({"inventory_enabled": True, "auth_required": "none"}, "deploy_requires_authentication"),
            ({"inventory_enabled": True, "auth_required": "client_credentials"}, None),
            ({"inventory_enabled": True, "auth_required": "basic_auth"}, None),
        ]
        for state, error in cases:
            with self.subTest(state=state):
                with mock.patch.object(glpi_agents, "is_running", return_value=True), \
                        mock.patch.object(glpi_agents, "run", return_value=state):
                    result = agents_step({"deploy": "enabled", "inventory": "unmanaged"})
                if error:
                    self.assert_refused(result, error)
                else:
                    self.assert_accepted(result)

    def test_unmanaged_inventory_is_accepted_when_glpi_is_stopped(self):
        with mock.patch.object(glpi_agents, "is_running", return_value=False), \
                mock.patch.object(glpi_agents, "run", side_effect=AssertionError("GLPI must not be asked")):
            result = agents_step({"deploy": "enabled", "inventory": "unmanaged"})
        self.assert_accepted(result)


if __name__ == "__main__":
    unittest.main()
