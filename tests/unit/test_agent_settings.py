#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import unittest

from helper import run_step  # sets the import path of glpi_agents, so it stays first
import glpi_agents


class AgentSettingsTest(unittest.TestCase):
    def test_new_install_gets_the_safe_defaults(self):
        self.assertEqual(
            glpi_agents.agent_settings({}),
            {"inventory": "enabled", "inventory_auth": "client_credentials", "deploy": "disabled"},
        )

    def test_older_instance_keeps_what_the_admin_set_in_glpi(self):
        self.assertEqual(
            glpi_agents.agent_settings({"TRAEFIK_HOST": "glpi.example.org"}),
            {"inventory": "unmanaged", "inventory_auth": "client_credentials", "deploy": "unmanaged"},
        )

    def test_saved_values_are_kept(self):
        env = {"TRAEFIK_HOST": "glpi.example.org", "INVENTORY": "disabled", "INVENTORY_AUTH": "basic_auth", "DEPLOY": "enabled"}
        self.assertEqual(
            glpi_agents.agent_settings(env),
            {"inventory": "disabled", "inventory_auth": "basic_auth", "deploy": "enabled"},
        )

    def test_empty_saved_values_count_as_missing(self):
        env = {"INVENTORY": "", "INVENTORY_AUTH": "", "DEPLOY": ""}
        self.assertEqual(
            glpi_agents.agent_settings(env),
            {"inventory": "enabled", "inventory_auth": "client_credentials", "deploy": "disabled"},
        )


FORM = {
    "host": "glpi.example.org",
    "lets_encrypt": True,
    "user_domain": "",
    "admin_group": "",
    "ldap_sync": False,
    "mail_from": "",
    "language": "en_GB",
}


def saved_env(result):
    return {call[1]: call[2] for call in result.calls if call[0] == "set_env"}


class ConfigureEnvironmentTest(unittest.TestCase):
    def test_new_install_saves_the_defaults(self):
        # The step saves the host too, the defaults must still come from before that
        saved = saved_env(run_step("configure-module", "10configure_environment_vars", FORM))
        self.assertEqual(saved["TRAEFIK_HOST"], "glpi.example.org")
        self.assertEqual(saved["INVENTORY"], "enabled")
        self.assertEqual(saved["INVENTORY_AUTH"], "client_credentials")
        self.assertEqual(saved["DEPLOY"], "disabled")

    def test_older_instance_saves_unmanaged(self):
        env = {"TRAEFIK_HOST": "glpi.example.org"}
        saved = saved_env(run_step("configure-module", "10configure_environment_vars", FORM, env))
        self.assertEqual(saved["INVENTORY"], "unmanaged")
        self.assertEqual(saved["DEPLOY"], "unmanaged")

    def test_saved_values_stay_when_the_form_omits_them(self):
        # A reconfigure from an older caller must not reset the agent settings
        env = {"TRAEFIK_HOST": "glpi.example.org", "INVENTORY": "disabled", "INVENTORY_AUTH": "basic_auth", "DEPLOY": "enabled"}
        saved = saved_env(run_step("configure-module", "10configure_environment_vars", FORM, env))
        self.assertEqual(saved["INVENTORY"], "disabled")
        self.assertEqual(saved["INVENTORY_AUTH"], "basic_auth")
        self.assertEqual(saved["DEPLOY"], "enabled")

    def test_values_sent_by_the_caller_win(self):
        form = dict(FORM, inventory="disabled", inventory_auth="none", deploy="enabled")
        saved = saved_env(run_step("configure-module", "10configure_environment_vars", form))
        self.assertEqual(saved["INVENTORY"], "disabled")
        self.assertEqual(saved["INVENTORY_AUTH"], "none")
        self.assertEqual(saved["DEPLOY"], "enabled")


if __name__ == "__main__":
    unittest.main()
