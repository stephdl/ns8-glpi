//
// Copyright (C) 2026 Nethesis S.r.l.
// SPDX-License-Identifier: GPL-3.0-or-later
//

// renovate: datasource=github-releases packageName=glpi-project/glpi-agent
export const GLPI_AGENT_VERSION = "1.21";

// GLPI reports "1.21-1": compared on the numbers before the package revision
function versionNumbers(version) {
  return String(version || "")
    .split("-")[0]
    .split(".")
    .map((part) => parseInt(part, 10) || 0);
}

// True when an agent runs an older version than the install commands give
export function isOutdated(version) {
  if (!version) {
    return false;
  }
  const have = versionNumbers(version);
  const want = versionNumbers(GLPI_AGENT_VERSION);
  for (let i = 0; i < Math.max(have.length, want.length); i++) {
    if ((have[i] || 0) !== (want[i] || 0)) {
      return (have[i] || 0) < (want[i] || 0);
    }
  }
  return false;
}
