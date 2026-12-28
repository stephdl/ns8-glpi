#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import contextlib
import io
import json
import os
import runpy
import subprocess
import sys
import tempfile
from types import SimpleNamespace

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
IMAGEROOT = os.path.join(ROOT, "imageroot")

# Set before glpi_agents is imported, or a local run would write pypkg/__pycache__
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(IMAGEROOT, "pypkg"))

import agent  # noqa: E402
import glpi_agents  # noqa: E402,F401


def step_path(action, step):
    return os.path.join(IMAGEROOT, "actions", action, step)


def run_step(action, step, *args, **kwargs):
    """Run one action step in this process, as the agent of NS8 would run it."""
    return run_python(step_path(action, step), *args, **kwargs)


def run_python(path, stdin=None, env=None, files=None, route=None, route_in_use=False, domains=(),
               bound_domains=()):
    """Run one Python script of imageroot in this process.

    The script runs in an empty working directory, with only the given environment.
    A test can replace glpi_agents.run, the socket or TLS around this call.
    files maps a relative path to its content, for files the step looks for.
    route_in_use is the answer of Traefik when the step asks if a host is taken.
    domains are the user domains of the cluster, bound_domains those bound to the module.
    """
    agent.reset(route, route_in_use, domains, bound_domains)
    out = io.StringIO()
    err = io.StringIO()
    saved_env = dict(os.environ)
    saved_stdin = sys.stdin
    saved_cwd = os.getcwd()
    code = 0
    with tempfile.TemporaryDirectory() as workdir:
        for name, content in (files or {}).items():
            file_path = os.path.join(workdir, name)
            os.makedirs(os.path.dirname(file_path), exist_ok=True)
            with open(file_path, "w") as fp:
                fp.write(content)
        os.environ.clear()
        os.environ["AGENT_INSTALL_DIR"] = workdir
        os.environ.update(env or {})
        sys.stdin = io.StringIO(json.dumps(stdin) if stdin is not None else "")
        os.chdir(workdir)
        try:
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                try:
                    runpy.run_path(path, run_name="__main__")
                except SystemExit as ex:
                    code = ex.code or 0
        finally:
            os.chdir(saved_cwd)
            sys.stdin = saved_stdin
            os.environ.clear()
            os.environ.update(saved_env)
    return SimpleNamespace(
        code=code,
        stdout=out.getvalue(),
        stderr=err.getvalue(),
        output=json.loads(out.getvalue()) if out.getvalue() else None,
        calls=list(agent.calls),
    )


def run_script(path, env=None, files=None, fakes=None):
    """Run a shell script of imageroot in an empty working directory.

    fakes maps a command name to the body of a bash script that stands in for it.
    The fakes come first in PATH, so the script never reaches the real podman or systemctl.
    Each fake appends its name and arguments to calls.log, one line per call.
    files maps a relative path to its content, as in run_step.
    The result also holds the files left in the working directory, with their content.
    """
    with tempfile.TemporaryDirectory() as tmp:
        workdir = os.path.join(tmp, "work")
        fakedir = os.path.join(tmp, "fakes")
        log = os.path.join(tmp, "calls.log")
        os.makedirs(workdir)
        os.makedirs(fakedir)
        open(log, "w").close()
        for name, content in (files or {}).items():
            file_path = os.path.join(workdir, name)
            os.makedirs(os.path.dirname(file_path), exist_ok=True)
            with open(file_path, "w") as fp:
                fp.write(content)
        for name, body in (fakes or {}).items():
            fake = os.path.join(fakedir, name)
            with open(fake, "w") as fp:
                fp.write("#!/bin/bash\n")
                fp.write('echo "$(basename "$0") $*" >> "${FAKE_CALLS_LOG}"\n')
                fp.write(body + "\n")
            os.chmod(fake, 0o755)
        run_env = {
            "PATH": fakedir + os.pathsep + os.environ.get("PATH", "/usr/bin:/bin"),
            "FAKE_CALLS_LOG": log,
        }
        run_env.update(env or {})
        proc = subprocess.run(
            ["bash", os.path.join(IMAGEROOT, path)],
            cwd=workdir,
            env=run_env,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
        )
        left = {}
        for dirpath, _dirs, names in os.walk(workdir):
            for name in names:
                file_path = os.path.join(dirpath, name)
                with open(file_path) as fp:
                    left[os.path.relpath(file_path, workdir)] = fp.read()
        with open(log) as fp:
            calls = fp.read().splitlines()
    return SimpleNamespace(
        code=proc.returncode,
        stdout=proc.stdout,
        stderr=proc.stderr,
        files=left,
        calls=calls,
    )
