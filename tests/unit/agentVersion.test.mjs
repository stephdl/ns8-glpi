//
// Copyright (C) 2026 Nethesis S.r.l.
// SPDX-License-Identifier: GPL-3.0-or-later
//

import test from "node:test";
import assert from "node:assert/strict";
import { GLPI_AGENT_VERSION, isOutdated } from "../../ui/src/agentVersion.js";

// Built from the pinned version, so a Renovate update does not break the tests
const [major, minor] = GLPI_AGENT_VERSION.split(".").map(Number);
// Minor 0 has no older minor, so the previous major stands in
const older = minor > 0 ? `${major}.${minor - 1}` : `${major - 1}.99`;
const newer = `${major}.${minor + 1}`;

test("an older version is outdated", () => {
  assert.equal(isOutdated(older), true);
  assert.equal(isOutdated(`${major - 1}.${minor}`), true);
});

test("the same version is not outdated", () => {
  assert.equal(isOutdated(GLPI_AGENT_VERSION), false);
});

test("a newer version is not outdated", () => {
  assert.equal(isOutdated(newer), false);
  assert.equal(isOutdated(`${major + 1}.0`), false);
});

test("the package revision is ignored", () => {
  assert.equal(isOutdated(`${GLPI_AGENT_VERSION}-1`), false);
  assert.equal(isOutdated(`${older}-1`), true);
});

test("a missing version is not outdated", () => {
  assert.equal(isOutdated(""), false);
  assert.equal(isOutdated(undefined), false);
  assert.equal(isOutdated(null), false);
});

test("a different number of parts is compared with zeros", () => {
  assert.equal(isOutdated(String(major)), minor > 0);
  assert.equal(isOutdated(`${GLPI_AGENT_VERSION}.0`), false);
  assert.equal(isOutdated(`${GLPI_AGENT_VERSION}.1`), false);
});

test("the numbers are compared as numbers, not as text", () => {
  assert.equal(isOutdated(`${major}.${minor + 100}`), false);
  assert.equal(isOutdated(`${major}.${minor + 9}`), false);
});
