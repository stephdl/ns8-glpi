#!/usr/bin/env python3

#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

# Small SMTP server for the tests: smtpd left the Python standard library in 3.12.
# It wants the AUTH PLAIN login given as arguments, and appends every session to a file.
#
#   smtp_sink.py <port> <user> <password> <output file>

import base64
import socketserver
import sys

port, user, password, output = sys.argv[1:5]


def login_is_valid(line):
    try:
        mechanism, response = line.split(" ")[1:]
        # The first field, an optional identity, differs between clients
        fields = base64.b64decode(response).decode().split("\0")[1:]
    except ValueError:
        return False
    return mechanism == "PLAIN" and fields == [user, password]


class Handler(socketserver.StreamRequestHandler):
    def reply(self, line):
        self.wfile.write(line.encode() + b"\r\n")

    def read_message(self):
        lines = []
        for raw in self.rfile:
            if raw.rstrip(b"\r\n") == b".":
                break
            lines.append(raw.decode(errors="replace"))
        return "".join(lines)

    def handle(self):
        session = []
        logged_in = False
        self.reply("220 smtp-sink")
        for raw in self.rfile:
            line = raw.decode(errors="replace").rstrip("\r\n")
            verb = line.split(" ")[0].upper()
            if verb == "EHLO":
                session.append(line)
                self.reply("250-smtp-sink")
                self.reply("250 AUTH PLAIN")
            elif verb == "AUTH":
                logged_in = login_is_valid(line)
                self.reply("235 ok" if logged_in else "535 wrong login")
            elif verb == "QUIT":
                self.reply("221 bye")
                break
            elif not logged_in and verb in ("MAIL", "RCPT", "DATA"):
                self.reply("530 login first")
            elif verb == "DATA":
                self.reply("354 go on")
                session.append(self.read_message())
                with open(output, "a") as fp:
                    fp.write("\n".join(session) + "\n")
                self.reply("250 saved")
            else:
                session.append(line)
                self.reply("250 ok")


class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True


Server(("127.0.0.1", int(port)), Handler).serve_forever()
