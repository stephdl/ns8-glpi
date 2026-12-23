#!/bin/sh

#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

# Install GLPI Agent on Linux or macOS and link it to the ns8-glpi module. The Enrollment page of the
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
#
# With --update, it needs no secret and leaves the configuration alone: it only installs another
# agent version, then sends an inventory. It exits at once when the version is already there, so
# a GLPI deploy package can run it on every computer:
#
#   curl -fsSL https://raw.githubusercontent.com/stephdl/ns8-glpi/<tag>/scripts/enroll.sh \
#       | sh -s -- --update --version <agent version>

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
update=0

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

# SHA-256 of the default version, in the format of the list published with each release. The file
# name holds the version, so a line never applies to another version.
checksums="
bde7235d77ca54766903ba4eda4a637e17e05e5ed489019c69e9b33bbef69395  glpi-agent-1.21-linux-installer.pl
8bc6e200fd100f2f818d9b0028c94b7a624c497a33547789c4bd2aeea8a0d69a  GLPI-Agent-1.21_arm64.pkg
58ec0511da542e582cf62d31f783629a0e748f0e83520c41a1024d3c026bcf70  GLPI-Agent-1.21_x86_64.pkg
"

while [ $# -gt 0 ]; do
    case "$1" in
        --server) server="$2"; shift 2 ;;
        --client-id) client_id="$2"; shift 2 ;;
        --user) user="$2"; shift 2 ;;
        --tag) tag="$2"; shift 2 ;;
        --fingerprint) fingerprint="$2"; shift 2 ;;
        --httpd-trust) httpd_trust="$2"; shift 2 ;;
        --deploy) deploy=1; shift ;;
        --update) update=1; shift ;;
        --version) version="$2"; shift 2 ;;
        *) fail "unknown option $1" ;;
    esac
done

[ "$(id -u)" = 0 ] || fail "run this script as root, for example after sudo -i"
[ "$update" = 1 ] || [ -n "$server" ] || fail "--server is required"
if [ -n "$client_id$user" ] && [ -z "${GLPI_AGENT_SECRET:-}" ]; then
    fail "set GLPI_AGENT_SECRET"
fi

case "$(uname -s)" in
    Linux)
        confdir=/etc/glpi-agent/conf.d
        agent=/usr/bin/glpi-agent
        ;;
    Darwin)
        confdir=/Applications/GLPI-Agent/etc/conf.d
        agent=/Applications/GLPI-Agent/bin/glpi-agent
        ;;
    *)
        fail "unsupported system $(uname -s)"
        ;;
esac

# "GLPI Agent (1.21-1)" gives 1.21, nothing when the agent is missing
installed_version() {
    "$agent" --version 2>/dev/null | sed -n 's/^GLPI Agent (\([0-9][0-9.]*\)[-)].*/\1/p' | head -n 1
}

current=$(installed_version)
if [ "$update" = 1 ]; then
    [ -n "$current" ] || fail "GLPI Agent is not installed: use the install command of the Enrollment page"
    [ -f "$confdir/ns8.cfg" ] || fail "this agent was not installed from the Enrollment page"
    if [ "$current" = "$version" ]; then
        echo "GLPI Agent $version is already installed"
        exit 0
    fi
fi

releases="https://github.com/glpi-project/glpi-agent/releases/download/$version"
workdir=$(mktemp -d)
trap 'rm -rf "$workdir"' EXIT

# Stops before an installer runs when its SHA-256 is unknown or different. Another version than the
# default one uses the list published with its release: a weaker check, because the list comes
# from the same place as the installer.
check_download() {
    file="$1"
    expected=$(echo "$checksums" | awk -v name="$file" '$2 == name { print $1; exit }')
    source="this script"
    if [ -z "$expected" ]; then
        list="glpi-agent-$version.sha256"
        source="the list published with the release"
        if curl -fsSL --retry 3 -o "$workdir/$list" "$releases/$list"; then
            expected=$(awk -v name="$file" '$2 == name { print $1; exit }' "$workdir/$list")
        fi
        [ -n "$expected" ] || fail "no checksum found for $file, it was not installed"
    fi
    # macOS has shasum, and sha256sum only in its latest versions
    if command -v sha256sum >/dev/null 2>&1; then
        actual=$(sha256sum "$workdir/$file" | cut -d " " -f 1)
    else
        actual=$(shasum -a 256 "$workdir/$file" | cut -d " " -f 1)
    fi
    [ "$actual" = "$expected" ] || fail "wrong checksum for $file, it was not installed"
    echo "Checksum of $file verified with $source"
}

case "$(uname -s)" in
    Linux)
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
        check_download "$installer"
        type=""
        # Deploy and collect tasks are not installed by default since agent 1.8.
        # An update keeps the tasks already installed: the installer selects them by itself
        if [ "$deploy" = 1 ]; then type="--type=deploy,collect"; fi
        # shellcheck disable=SC2086
        perl "$workdir/$installer" --install --silent $type || fail "the agent installer failed"
        ;;
    Darwin)
        # The package names follow uname -m: arm64 or x86_64
        pkg="GLPI-Agent-${version}_$(uname -m).pkg"
        if [ "$current" != "$version" ]; then
            curl -fsSL -o "$workdir/$pkg" "$releases/$pkg" || fail "cannot download $pkg"
            check_download "$pkg"
            installer -pkg "$workdir/$pkg" -target / >/dev/null || fail "the agent package failed to install"
        fi
        ;;
esac
[ "$(installed_version)" = "$version" ] || fail "GLPI Agent $version did not install, $(installed_version) is there"

# The installer has no OAuth option: the settings go to a conf.d file, read after agent.cfg.
# It is written private, then moved in place, so the secret is never readable by others
if [ "$update" = 0 ]; then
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
fi

case "$(uname -s)" in
    Linux) systemctl restart glpi-agent ;;
    Darwin) launchctl kickstart -k system/com.teclib.glpi-agent ;;
esac

# A first inventory now proves the link, and tells why when it fails
log="$workdir/first-run.log"
"$agent" --force --logger=stderr >"$log" 2>&1 || true
if grep -q "New inventory" "$log"; then
    if [ "$update" = 1 ]; then
        echo "GLPI Agent updated from $current to $version"
    else
        echo "GLPI Agent $version is linked to $server"
    fi
    exit 0
fi
grep -E "\[error\]" "$log" >&2 || tail -5 "$log" >&2
# The HTTP status with its reason: a bare number may be a size or an ID in the log
if grep -qE "401 Unauthorized|Authorization header required|Wrong login or password" "$log"; then
    fail "GLPI refused the credentials: the key was removed or its secret regenerated"
elif grep -q "certificate verify failed" "$log"; then
    fail "the GLPI certificate changed: run the new command of the Enrollment page"
elif grep -qE "403 Forbidden|Inventory is disabled" "$log"; then
    fail "the inventory is disabled in GLPI"
fi
fail "the first inventory failed"
