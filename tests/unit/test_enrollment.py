#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import hashlib
import socket
import ssl
import unittest
from contextlib import contextmanager
from unittest import mock

from helper import run_step  # sets the import path of glpi_agents, so it stays first
import glpi_agents

DEFAULT_NAME = "ns8-glpi-default.invalid"
HOST = "glpi.example.org"


def fingerprint(certificate):
    return "sha256$" + hashlib.sha256(certificate).hexdigest()


class FakeTls:
    def __init__(self, certificate):
        self.certificate = certificate

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False

    def getpeercert(self, binary_form=False):
        return self.certificate


@contextmanager
def fake_traefik(certs=None, refuse=False):
    """Serve a certificate that depends on the server name, as Traefik does.

    A name missing from certs gets a certificate made from the name, so each name has its own.
    """
    def create_connection(*args, **kwargs):
        if refuse:
            raise ConnectionRefusedError("refused")
        return FakeTls(b"")

    def wrap_socket(self, sock, server_hostname=None, **kwargs):
        # Traefik serves a self-signed certificate: a context that checks it gets no fingerprint
        if self.verify_mode != ssl.CERT_NONE or self.check_hostname:
            raise ssl.SSLCertVerificationError("self-signed certificate")
        return FakeTls((certs or {}).get(server_hostname, b"cert of " + server_hostname.encode()))

    with mock.patch.object(socket, "create_connection", create_connection), \
            mock.patch.object(ssl.SSLContext, "wrap_socket", wrap_socket):
        yield


def enrollment(host=HOST, lets_encrypt=False, **tls):
    env = {"MODULE_ID": "glpi1"}
    if host is not None:
        env["TRAEFIK_HOST"] = host
    state = {"inventory_enabled": True, "auth_required": "client_credentials"}
    with fake_traefik(**tls), mock.patch.object(glpi_agents, "run", return_value=state):
        return run_step("get-enrollment", "20read", env=env, route={"lets_encrypt": lets_encrypt})


class PinnedFingerprintTest(unittest.TestCase):
    def test_lets_encrypt_pins_the_default_certificate_only(self):
        result = enrollment(lets_encrypt=True)
        self.assertEqual(result.code, 0)
        self.assertEqual(result.output["ssl_fingerprint"], fingerprint(b"cert of " + DEFAULT_NAME.encode()))

    def test_without_lets_encrypt_the_host_certificate_follows(self):
        result = enrollment(lets_encrypt=False)
        expected = ",".join([
            fingerprint(b"cert of " + DEFAULT_NAME.encode()),
            fingerprint(b"cert of " + HOST.encode()),
        ])
        self.assertEqual(result.output["ssl_fingerprint"], expected)

    def test_the_same_certificate_is_listed_once(self):
        result = enrollment(certs={DEFAULT_NAME: b"shared", HOST: b"shared"})
        self.assertEqual(result.output["ssl_fingerprint"], fingerprint(b"shared"))

    def test_without_a_host_only_the_default_certificate_is_pinned(self):
        result = enrollment(host="")
        self.assertEqual(result.output["ssl_fingerprint"], fingerprint(b"cert of " + DEFAULT_NAME.encode()))

    def test_refused_connection_gives_an_empty_value(self):
        result = enrollment(refuse=True)
        self.assertEqual(result.code, 0)
        self.assertEqual(result.output["ssl_fingerprint"], "")


if __name__ == "__main__":
    unittest.main()
