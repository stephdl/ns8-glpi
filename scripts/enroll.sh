#!/bin/sh

#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

# Install GLPI Agent on Linux or macOS and link it to the ns8-glpi module. The Agents page of the
# module shows the command to run, with the tag of its own release in the URL:
#
#   curl -fsSL https://raw.githubusercontent.com/stephdl/ns8-glpi/<tag>/scripts/enroll.sh \
#       | GLPI_AGENT_SECRET='<secret>' sh -s -- --server <url> --client-id <id> --tag <tag> \
#         --fingerprint <sha256$...> [--httpd-trust <ip>] [--deploy] [--version <agent version>]
#
# Run it as root. With --user instead of --client-id, the secret is the basic authentication
# password. The secret comes from the environment, so it does not show in the process list. On
# macOS the command exports it, then runs sudo --preserve-env=GLPI_AGENT_SECRET: written
# "sudo GLPI_AGENT_SECRET=...", it would be an argument of sudo, readable with ps.
# Running it again only updates the configuration: use it after a secret regeneration.

set -eu

# renovate: datasource=github-releases packageName=glpi-project/glpi-agent
version=1.21
server=""
client_id=""
user=""
tag=""
fingerprint=""
httpd_trust=""
deploy=0

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

while [ $# -gt 0 ]; do
    case "$1" in
        --server) server="$2"; shift 2 ;;
        --client-id) client_id="$2"; shift 2 ;;
        --user) user="$2"; shift 2 ;;
        --tag) tag="$2"; shift 2 ;;
        --fingerprint) fingerprint="$2"; shift 2 ;;
        --httpd-trust) httpd_trust="$2"; shift 2 ;;
        --deploy) deploy=1; shift ;;
        --version) version="$2"; shift 2 ;;
        *) fail "unknown option $1" ;;
    esac
done

[ -n "$server" ] || fail "--server is required"
[ "$(id -u)" = 0 ] || fail "run this script as root, for example after sudo -i"
if [ -n "$client_id$user" ] && [ -z "${GLPI_AGENT_SECRET:-}" ]; then
    fail "set GLPI_AGENT_SECRET"
fi

releases="https://github.com/glpi-project/glpi-agent/releases/download/$version"
workdir=$(mktemp -d)
trap 'rm -rf "$workdir"' EXIT

case "$(uname -s)" in
    Linux)
        confdir=/etc/glpi-agent/conf.d
        agent=glpi-agent
        # Minimal installs such as Rocky Linux have no Perl, the installer is a Perl script
        if ! command -v perl >/dev/null 2>&1; then
            if command -v dnf >/dev/null 2>&1; then
                dnf -y -q install perl >/dev/null
            elif command -v apt-get >/dev/null 2>&1; then
                apt-get -y -qq install perl >/dev/null
            else
                fail "install Perl first"
            fi
        fi
        installer="glpi-agent-$version-linux-installer.pl"
        curl -fsSL -o "$workdir/$installer" "$releases/$installer" || fail "cannot download $installer"
        type=""
        # Deploy and collect tasks are not installed by default since agent 1.8
        if [ "$deploy" = 1 ]; then type="--type=deploy,collect"; fi
        # shellcheck disable=SC2086
        perl "$workdir/$installer" --install --silent $type || fail "the agent installer failed"
        ;;
    Darwin)
        confdir=/Applications/GLPI-Agent/etc/conf.d
        agent=/Applications/GLPI-Agent/bin/glpi-agent
        # The package names follow uname -m: arm64 or x86_64
        pkg="GLPI-Agent-${version}_$(uname -m).pkg"
        if [ "$("$agent" --version 2>/dev/null | grep -o "$version" || true)" != "$version" ]; then
            curl -fsSL -o "$workdir/$pkg" "$releases/$pkg" || fail "cannot download $pkg"
            installer -pkg "$workdir/$pkg" -target / >/dev/null || fail "the agent package failed to install"
        fi
        ;;
    *)
        fail "unsupported system $(uname -s)"
        ;;
esac

# The installer has no OAuth option: the settings go to a conf.d file, read after agent.cfg.
# It is written private, then moved in place, so the secret is never readable by others
mkdir -p "$confdir"
umask 077
{
    echo "server = $server"
    if [ -n "$tag" ]; then echo "tag = $tag"; fi
    if [ -n "$client_id" ]; then
        echo "oauth-client-id = $client_id"
        echo "oauth-client-secret = $GLPI_AGENT_SECRET"
    elif [ -n "$user" ]; then
        echo "user = $user"
        echo "password = $GLPI_AGENT_SECRET"
    fi
    # A pinned fingerprint is trusted besides the normal check: a Let's Encrypt certificate still passes
    if [ -n "$fingerprint" ]; then echo "ssl-fingerprint = $fingerprint"; fi
    # Lets GLPI ask for an inventory now, from this server only
    if [ -n "$httpd_trust" ]; then echo "httpd-trust = $httpd_trust"; fi
} > "$workdir/ns8.cfg"
mv -f "$workdir/ns8.cfg" "$confdir/ns8.cfg"

case "$(uname -s)" in
    Linux) systemctl restart glpi-agent ;;
    Darwin) launchctl kickstart -k system/com.teclib.glpi-agent ;;
esac

# A first inventory now proves the link, and tells why when it fails
log="$workdir/first-run.log"
"$agent" --force --logger=stderr >"$log" 2>&1 || true
if grep -q "New inventory" "$log"; then
    echo "GLPI Agent $version is linked to $server"
    exit 0
fi
grep -E "\[error\]" "$log" >&2 || tail -5 "$log" >&2
# The HTTP status with its reason: a bare number may be a size or an ID in the log
if grep -qE "401 Unauthorized|Authorization header required|Wrong login or password" "$log"; then
    fail "GLPI refused the credentials: the key was removed or its secret regenerated"
elif grep -q "certificate verify failed" "$log"; then
    fail "the GLPI certificate changed: run the new command of the Agents page"
elif grep -qE "403 Forbidden|Inventory is disabled" "$log"; then
    fail "the inventory is disabled in GLPI"
fi
fail "the first inventory failed"
