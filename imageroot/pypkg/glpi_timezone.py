#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import os
import sys
import agent

FALLBACK = "UTC"
# Bounds the walk through the links of tzdata.zi, in case of a loop
MAX_LINKS = 10


def node_timezone(localtime="/etc/localtime", zoneinfo="/usr/share/zoneinfo"):
    """Return the time zone name of the node, as PHP and the MariaDB image both know it.

    Gives UTC, with a warning on stderr, when the name cannot be read.
    """
    try:
        return _read_timezone(localtime, zoneinfo)
    except (OSError, ValueError) as ex:
        print(agent.SD_WARNING + f"cannot read the time zone of the node, using {FALLBACK}: {ex}", file=sys.stderr)
        return FALLBACK


def _zone_name(localtime, zoneinfo):
    if not os.path.islink(localtime):
        raise ValueError(f"{localtime} is not a link")
    target = os.path.normpath(os.path.join(os.path.dirname(localtime), os.readlink(localtime)))
    name = os.path.relpath(target, os.path.normpath(zoneinfo))
    if name.startswith(".."):
        # The link may pass through other links, such as a merged /usr
        name = os.path.relpath(os.path.realpath(localtime), os.path.realpath(zoneinfo))
    if name.startswith("..") or name == ".":
        raise ValueError(f"{localtime} does not point into {zoneinfo}")
    return name


def _read_timezone(localtime, zoneinfo):
    name = _zone_name(localtime, zoneinfo)
    zones = set()
    links = {}
    with open(os.path.join(zoneinfo, "tzdata.zi"), encoding="utf-8") as table:
        for line in table:
            fields = line.split()
            if len(fields) >= 2 and fields[0] == "Z":
                zones.add(fields[1])
            elif len(fields) == 3 and fields[0] == "L":
                links[fields[2]] = fields[1]
    # Old names like US/Eastern work in PHP, but MariaDB may not know them and stays in UTC
    for _ in range(MAX_LINKS):
        if name in zones:
            return name
        if name not in links:
            break
        name = links[name]
    raise ValueError(f"{name} is not a zone of tzdata.zi")
