#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

# Stands in for the agent module of NS8, which only exists on a node.
# It has only what the action steps call, so a wrong function name fails a test.
# It records the calls, to check what a step asked the platform to do.

import sys
from types import ModuleType

SD_ERR = "<3>"
SD_WARNING = "<4>"

calls = []
route = {}
# What Traefik answers when a step asks if another route serves a host
route_in_use = False


def reset(new_route=None, new_route_in_use=False):
    global route_in_use
    calls.clear()
    route.clear()
    route.update(new_route or {})
    route_in_use = new_route_in_use


def set_weight(name, weight):
    calls.append(("set_weight", name, weight))


def set_status(status):
    calls.append(("set_status", status))


def set_env(name, value):
    calls.append(("set_env", name, value))


def dump_env():
    calls.append(("dump_env",))


def get_route(module_id):
    calls.append(("get_route", module_id))
    return dict(route)


def http_route_in_use(domain):
    calls.append(("http_route_in_use", domain))
    return route_in_use


def assert_exp(exp, message="Assertion failed"):
    if not exp:
        print(message, file=sys.stderr)
        sys.exit(2)


def bind_user_domains(domains):
    calls.append(("bind_user_domains", domains))


class _Tasks:
    def run(self, agent_id, action, data):
        calls.append(("tasks.run", agent_id, action, data))
        return {"exit_code": 0, "output": "", "error": ""}


tasks = _Tasks()


class Ldapproxy:
    def get_domains_list(self):
        return []


# The steps import agent.ldapproxy, a package module on a node
ldapproxy = ModuleType(__name__ + ".ldapproxy")
ldapproxy.Ldapproxy = Ldapproxy
sys.modules[ldapproxy.__name__] = ldapproxy
