#!/bin/bash

#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

# Compare the SHA-256 lines of the enrollment scripts with the list published with the agent
# release. The QEMU test installs only the Linux file, so a wrong Windows or macOS line would pass
# there. It also catches a Renovate update that changed the version but not the hashes.

cd "$(dirname "$0")/.." || exit 1

failed=0

error() {
    echo "ERROR: $*"
    failed=1
}

sh_version=$(sed -n 's/^version=\([0-9][0-9.]*\)$/\1/p' scripts/enroll.sh)
# shellcheck disable=SC2016 # the dollar sign belongs to the PowerShell variable
ps1_version=$(sed -n 's/^ *\[string\]\$Version = "\([0-9][0-9.]*\)"$/\1/p' scripts/enroll.ps1)
ui_version=$(sed -n 's/^export const GLPI_AGENT_VERSION = "\([0-9][0-9.]*\)";$/\1/p' ui/src/agentVersion.js)
echo "Default version: enroll.sh ${sh_version}, enroll.ps1 ${ps1_version}, agentVersion.js ${ui_version}"
if [ -z "${sh_version}" ] || [ "${sh_version}" != "${ps1_version}" ] || [ "${sh_version}" != "${ui_version}" ]; then
    error "the default agent version is not the same in the three files"
fi
version="${sh_version}"

# The lines between the opening and the closing line of the checksum block of each script
sh_lines=$(sed -n '/^checksums="$/,/^"$/{/^checksums="$/d;/^"$/d;p;}' scripts/enroll.sh)
# shellcheck disable=SC2016 # the dollar sign belongs to the PowerShell variable
ps1_lines=$(sed -n '/^\$checksums = @"$/,/^"@$/{/^\$checksums = @"$/d;/^"@$/d;p;}' scripts/enroll.ps1)

# Each script reads only its own block, so a line in the wrong script counts as missing
has_line() {
    awk -v name="$2" '$2 == name { found = 1 } END { exit !found }' <<< "$1"
}
for file in "glpi-agent-${version}-linux-installer.pl" "GLPI-Agent-${version}_arm64.pkg" \
    "GLPI-Agent-${version}_x86_64.pkg"; do
    has_line "${sh_lines}" "${file}" || error "no checksum line for ${file} in enroll.sh"
done
has_line "${ps1_lines}" "GLPI-Agent-${version}-x64.msi" || error "no checksum line for GLPI-Agent-${version}-x64.msi in enroll.ps1"

list_url="https://github.com/glpi-project/glpi-agent/releases/download/${version}/glpi-agent-${version}.sha256"
if ! published=$(curl -fsSL --retry 5 --retry-delay 5 --retry-all-errors "${list_url}"); then
    error "cannot download ${list_url}"
fi
while IFS= read -r line; do
    [ -n "${line}" ] || continue
    if ! grep -qE '^[0-9a-f]{64}  [^ ]+$' <<< "${line}"; then
        error "badly formed line: ${line}"
    elif grep -qxF "${line}" <<< "${published}"; then
        echo "OK ${line}"
    else
        error "not in the published list: ${line}"
    fi
done <<< "${sh_lines}
${ps1_lines}"

if [ "${failed}" -ne 0 ]; then
    echo "Agent checksum check FAILED"
    exit 1
fi
echo "Agent checksum check passed"
