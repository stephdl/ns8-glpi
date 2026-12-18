#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import os
import sys
import json
import subprocess
import agent


def is_running():
    return subprocess.run(["systemctl", "--user", "-q", "is-active", "glpi-app.service"]).returncode == 0


def run(command, args=None, required=True):
    """Run a command of glpi/agents.php inside the GLPI container and return its JSON result.

    With required=False, a stopped or failing GLPI gives None instead of ending the action.
    """
    if not is_running():
        if not required:
            return None
        print(agent.SD_ERR + "glpi-app.service is not running", file=sys.stderr)
        sys.exit(1)
    with open(os.path.join(os.environ["AGENT_INSTALL_DIR"], "glpi", "agents.php"), "rb") as script:
        proc = subprocess.run(
            ["podman", "exec", "-i", "--env", f"NS8_COMMAND={command}", "--env", f"NS8_ARGS={json.dumps(args or {})}", "glpi-app", "php"],
            stdin=script, stdout=subprocess.PIPE,
        )
    if proc.returncode != 0:
        if not required:
            print(agent.SD_WARNING + f"GLPI agents command {command} failed", file=sys.stderr)
            return None
        print(agent.SD_ERR + f"GLPI agents command {command} failed", file=sys.stderr)
        sys.exit(proc.returncode)
    return json.loads(proc.stdout)


def agent_settings(env=os.environ):
    """Inventory, authentication and deploy settings in force, with the defaults filled in."""
    # A never configured instance is a new install. Updated, restored and cloned ones already have a host:
    # without saved settings they keep "unmanaged" and the GLPI settings an admin may have made by hand
    new_install = not env.get("TRAEFIK_HOST")
    return {
        "inventory": env.get("INVENTORY") or ("enabled" if new_install else "unmanaged"),
        "inventory_auth": env.get("INVENTORY_AUTH") or "client_credentials",
        "deploy": env.get("DEPLOY") or ("disabled" if new_install else "unmanaged"),
    }
