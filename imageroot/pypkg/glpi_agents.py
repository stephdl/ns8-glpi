#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import os
import sys
import json
import subprocess
import agent


def run(command, args=None):
    """Run a command of glpi/agents.php inside the GLPI container and return its JSON result."""
    if subprocess.run(["systemctl", "--user", "-q", "is-active", "glpi-app.service"]).returncode != 0:
        print(agent.SD_ERR + "glpi-app.service is not running", file=sys.stderr)
        sys.exit(1)
    with open(os.path.join(os.environ["AGENT_INSTALL_DIR"], "glpi", "agents.php"), "rb") as script:
        proc = subprocess.run(
            ["podman", "exec", "-i", "--env", f"NS8_COMMAND={command}", "--env", f"NS8_ARGS={json.dumps(args or {})}", "glpi-app", "php"],
            stdin=script, stdout=subprocess.PIPE,
        )
    if proc.returncode != 0:
        print(agent.SD_ERR + f"GLPI agents command {command} failed", file=sys.stderr)
        sys.exit(proc.returncode)
    return json.loads(proc.stdout)
