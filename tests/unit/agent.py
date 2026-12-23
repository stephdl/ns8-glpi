#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

# Stands in for the agent module of NS8, which only exists on a node.
# It has only what the action steps call, so a wrong function name fails a test.
# It records the calls, to check what a step asked the platform to do.

SD_ERR = "<3>"
SD_WARNING = "<4>"

calls = []
route = {}


def reset(new_route=None):
    calls.clear()
    route.clear()
    route.update(new_route or {})


def set_weight(name, weight):
    calls.append(("set_weight", name, weight))


def set_status(status):
    calls.append(("set_status", status))


def set_env(name, value):
    calls.append(("set_env", name, value))


def get_route(module_id):
    calls.append(("get_route", module_id))
    return dict(route)
