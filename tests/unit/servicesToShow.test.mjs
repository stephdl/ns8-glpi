//
// Copyright (C) 2026 Nethesis S.r.l.
// SPDX-License-Identifier: GPL-3.0-or-later
//

import test from "node:test";
import assert from "node:assert/strict";
import { servicesToShow } from "../../ui/src/servicesToShow.js";

function service(name, active, failed = false) {
  return { name, active, enabled: false, failed };
}

function names(list) {
  return list.map((s) => s.name);
}

const HOST = "glpi.example.org";

test("a configured instance with everything stopped shows the three services", () => {
  const services = [
    service("glpi", false),
    service("mariadb-app", false),
    service("glpi-app", false),
    service("glpi-ldap-sync", false),
  ];
  assert.deepEqual(names(servicesToShow(services, HOST)), [
    "glpi",
    "mariadb-app",
    "glpi-app",
  ]);
});

test("only the stopped service is shown", () => {
  const services = [
    service("glpi", true),
    service("mariadb-app", false),
    service("glpi-app", true),
    service("glpi-ldap-sync", false),
  ];
  assert.deepEqual(names(servicesToShow(services, HOST)), ["mariadb-app"]);
});

test("a healthy instance with an idle sync shows nothing", () => {
  const services = [
    service("glpi", true),
    service("mariadb-app", true),
    service("glpi-app", true),
    service("glpi-ldap-sync", false),
  ];
  assert.deepEqual(servicesToShow(services, HOST), []);
});

test("a failed sync is shown, with or without a host", () => {
  const services = [
    service("glpi", true),
    service("mariadb-app", true),
    service("glpi-app", true),
    service("glpi-ldap-sync", false, true),
  ];
  assert.deepEqual(names(servicesToShow(services, HOST)), ["glpi-ldap-sync"]);
  assert.deepEqual(names(servicesToShow(services, "")), ["glpi-ldap-sync"]);
});

test("a never configured instance shows nothing when all are inactive", () => {
  const services = [
    service("glpi", false),
    service("mariadb-app", false),
    service("glpi-app", false),
    service("glpi-ldap-sync", false),
  ];
  assert.deepEqual(servicesToShow(services, ""), []);
});

test("a never configured instance still shows a failed service", () => {
  const services = [
    service("glpi", false),
    service("mariadb-app", false, true),
    service("glpi-app", false),
  ];
  assert.deepEqual(names(servicesToShow(services, "")), ["mariadb-app"]);
});

test("a missing or empty list shows nothing", () => {
  assert.deepEqual(servicesToShow(undefined, HOST), []);
  assert.deepEqual(servicesToShow(null, HOST), []);
  assert.deepEqual(servicesToShow([], HOST), []);
});
