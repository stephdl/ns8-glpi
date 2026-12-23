#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import hashlib
import os
import re
import stat
import subprocess
import tempfile
import unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ENROLL = os.path.join(ROOT, "scripts", "enroll.sh")

# Commands found first in PATH: the script runs without root and without network.
# curl serves the files of the release folder, and fails as GitHub does on a missing one.
FAKES = {
    "id": "#!/bin/sh\necho 0\n",
    "uname": '#!/bin/sh\nif [ "$1" = -m ]; then echo arm64; else echo "$FAKE_SYSTEM"; fi\n',
    "curl": """#!/bin/sh
out=""
while [ $# -gt 0 ]; do
    case "$1" in
        -o) out="$2"; shift 2 ;;
        *) url="$1"; shift ;;
    esac
done
file="$FAKE_RELEASE/$(basename "$url")"
[ -f "$file" ] || exit 22
cp "$file" "$out"
""",
    # Each installer leaves a mark, so a test can tell it never ran
    "perl": '#!/bin/sh\ntouch "$FAKE_MARK"\n',
    "installer": '#!/bin/sh\ntouch "$FAKE_MARK"\n',
}


def default_version():
    with open(ENROLL) as script:
        return re.search(r"^version=(\S+)$", script.read(), re.MULTILINE).group(1)


class EnrollChecksumTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        base = self.tmp.name
        self.bin = os.path.join(base, "bin")
        self.release = os.path.join(base, "release")
        self.mark = os.path.join(base, "installer-ran")
        os.mkdir(self.bin)
        os.mkdir(self.release)
        for name, body in FAKES.items():
            path = os.path.join(self.bin, name)
            with open(path, "w") as fake:
                fake.write(body)
            os.chmod(path, stat.S_IRWXU)

    def add_file(self, name, content):
        with open(os.path.join(self.release, name), "wb") as release_file:
            release_file.write(content)

    def run_enroll(self, system="Linux", version=None):
        args = ["sh", ENROLL, "--server", "https://glpi.example.org"]
        if version:
            args += ["--version", version]
        env = {
            "PATH": self.bin + os.pathsep + os.environ["PATH"],
            "TMPDIR": self.tmp.name,
            "FAKE_SYSTEM": system,
            "FAKE_RELEASE": self.release,
            "FAKE_MARK": self.mark,
        }
        return subprocess.run(args, env=env, capture_output=True, text=True)

    def assert_stopped(self, result, message):
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(message, result.stderr)
        self.assertFalse(os.path.exists(self.mark), "the installer ran")

    def test_wrong_hash_of_the_default_version_on_linux(self):
        name = f"glpi-agent-{default_version()}-linux-installer.pl"
        self.add_file(name, b"not the real installer")
        result = self.run_enroll()
        self.assert_stopped(result, f"wrong checksum for {name}")

    def test_wrong_hash_of_the_default_version_on_macos(self):
        name = f"GLPI-Agent-{default_version()}_arm64.pkg"
        self.add_file(name, b"not the real package")
        result = self.run_enroll(system="Darwin")
        self.assert_stopped(result, f"wrong checksum for {name}")

    def test_no_published_list(self):
        self.add_file("glpi-agent-9.1-linux-installer.pl", b"installer")
        result = self.run_enroll(version="9.1")
        self.assert_stopped(result, "no checksum found for glpi-agent-9.1-linux-installer.pl")

    def test_published_list_without_the_file(self):
        content = b"installer"
        self.add_file("glpi-agent-9.1-linux-installer.pl", content)
        digest = hashlib.sha256(content).hexdigest()
        self.add_file("glpi-agent-9.1.sha256", f"{digest}  GLPI-Agent-9.1-x64.msi\n".encode())
        result = self.run_enroll(version="9.1")
        self.assert_stopped(result, "no checksum found for glpi-agent-9.1-linux-installer.pl")

    def test_wrong_hash_from_the_published_list(self):
        self.add_file("glpi-agent-9.1-linux-installer.pl", b"installer")
        digest = hashlib.sha256(b"another file").hexdigest()
        self.add_file("glpi-agent-9.1.sha256", f"{digest}  glpi-agent-9.1-linux-installer.pl\n".encode())
        result = self.run_enroll(version="9.1")
        self.assert_stopped(result, "wrong checksum for glpi-agent-9.1-linux-installer.pl")

    def test_good_hash_from_the_published_list(self):
        content = b"installer"
        self.add_file("glpi-agent-9.1-linux-installer.pl", content)
        digest = hashlib.sha256(content).hexdigest()
        self.add_file("glpi-agent-9.1.sha256", f"{digest}  glpi-agent-9.1-linux-installer.pl\n".encode())
        result = self.run_enroll(version="9.1")
        self.assertIn("verified with the list published with the release", result.stdout)
        # The fake installer installs nothing, so the script stops after it with another error
        self.assertTrue(os.path.exists(self.mark), "the installer did not run")


if __name__ == "__main__":
    unittest.main()
