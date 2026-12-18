<!--
  Copyright (C) 2026 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <NsModal size="large" :visible="isShown" @modal-hidden="isShown = false">
    <template slot="title">{{ $t("agents.update_title") }}</template>
    <template slot="content">
      <template v-if="enrollment">
        <p class="mg-bottom-md">
          {{
            $t("agents.update_intro", {
              version: agentVersion,
              count: outdatedCount,
            })
          }}
        </p>
        <h5 class="mg-bottom-sm">{{ $t("agents.update_one_title") }}</h5>
        <p class="mg-bottom-sm">{{ $t("agents.update_one_description") }}</p>
        <NsTabs
          :container="false"
          :aria-label="$t('agents.os_tabs')"
          class="update-tabs mg-bottom-md"
        >
          <cv-tab
            v-for="(tab, index) in osTabs"
            :key="'one-' + tab.id"
            :id="'one-' + tab.id"
            :label="$t(tab.label)"
            :selected="index === 0"
          >
            <NsCodeSnippet
              :copyTooltip="$t('agents.copy')"
              :copyFeedback="$t('agents.copied')"
              :feedbackAriaLabel="$t('agents.copied')"
              :expanded="true"
              :hideExpandButton="true"
              :wrapText="true"
              >{{ oneCommands[tab.id] }}</NsCodeSnippet
            >
          </cv-tab>
        </NsTabs>
        <h5 class="mg-bottom-sm">{{ $t("agents.update_fleet_title") }}</h5>
        <template v-if="enrollment.deploy_plugin.active">
          <p class="mg-bottom-sm">
            {{ $t("agents.update_fleet_description") }}
          </p>
          <NsTabs
            :container="false"
            :aria-label="$t('agents.os_tabs')"
            class="update-tabs"
          >
            <cv-tab
              v-for="(tab, index) in osTabs"
              :key="'fleet-' + tab.id"
              :id="'fleet-' + tab.id"
              :label="$t(tab.label)"
              :selected="index === 0"
            >
              <NsCodeSnippet
                :copyTooltip="$t('agents.copy')"
                :copyFeedback="$t('agents.copied')"
                :feedbackAriaLabel="$t('agents.copied')"
                :expanded="true"
                :hideExpandButton="true"
                :wrapText="true"
                >{{ fleetCommands[tab.id] }}</NsCodeSnippet
              >
            </cv-tab>
          </NsTabs>
        </template>
        <NsInlineNotification
          v-else
          kind="info"
          :title="$t('agents.update_fleet_needs_deploy_title')"
          :description="$t('agents.update_fleet_needs_deploy_description')"
          :showCloseButton="false"
          class="full-width"
        />
      </template>
    </template>
    <template slot="secondary-button">{{ core.$t("common.close") }}</template>
  </NsModal>
</template>

<script>
import { mapState } from "vuex";
import { GLPI_AGENT_VERSION } from "@/agentVersion";

// Script of the deploy action, encoded for powershell -EncodedCommand: UTF-16LE in base64.
// No quote of the script can then clash with the command line of the deploy action
function encodePowerShell(script) {
  let bytes = "";
  for (let i = 0; i < script.length; i++) {
    const code = script.charCodeAt(i);
    bytes += String.fromCharCode(code & 0xff, code >> 8);
  }
  return btoa(bytes);
}

export default {
  name: "AgentUpdateModal",
  data() {
    return {
      isShown: false,
      enrollment: null,
      outdatedCount: 0,
      agentVersion: GLPI_AGENT_VERSION,
      osTabs: [
        { id: "windows", label: "agents.tab_windows" },
        { id: "linux", label: "agents.tab_linux" },
        { id: "macos", label: "agents.tab_macos" },
      ],
    };
  },
  computed: {
    ...mapState(["core"]),
    scriptsUrl() {
      return this.enrollment.scripts_url;
    },
    shellUpdate() {
      return `curl -fsSL ${this.scriptsUrl}/enroll.sh | sh -s -- --update --version '${this.agentVersion}'`;
    },
    powershellUpdate() {
      return `& ([scriptblock]::Create((irm ${this.scriptsUrl}/enroll.ps1))) -Update -Version '${this.agentVersion}'`;
    },
    // grep pattern of the version line, "GLPI Agent (1.21-1)"
    versionPattern() {
      return "(" + this.agentVersion.replace(/\./g, "\\.") + "-";
    },
    oneCommands() {
      if (!this.enrollment) {
        return {};
      }
      return {
        windows: this.powershellUpdate,
        linux: this.shellUpdate,
        macos: this.shellUpdate.replace("| sh -s", "| sudo sh -s"),
      };
    },
    // The agent replaces itself while it runs the deploy job: the update starts detached, 30
    // seconds later, so the job ends first and reports its success
    fleetCommands() {
      if (!this.enrollment) {
        return {};
      }
      const pattern = this.versionPattern;
      // Windows builds print "GLPI Agent (1.21)", with no package release after the version
      const windowsPattern =
        "\\(" + this.agentVersion.replace(/\./g, "\\.") + "[-)]";
      const windowsScript = [
        `$v = & "$env:ProgramFiles\\GLPI-Agent\\glpi-agent.bat" --version | Out-String`,
        `if ($v -match '${windowsPattern}') { exit 0 }`,
        `$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -EncodedCommand ${encodePowerShell(
          this.powershellUpdate
        )}'`,
        "$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddSeconds(30)",
        "Register-ScheduledTask -TaskName 'GLPI Agent update' -Action $action -Trigger $trigger -User 'SYSTEM' -RunLevel Highest -Force | Out-Null",
      ].join("\n");
      return {
        windows: `powershell -NoProfile -ExecutionPolicy Bypass -EncodedCommand ${encodePowerShell(
          windowsScript
        )}`,
        linux:
          `/usr/bin/glpi-agent --version | grep -q '${pattern}' || ` +
          `systemd-run --on-active=30 --collect --unit "glpi-agent-update-$(date +%s)" ` +
          `/bin/sh -c "${this.shellUpdate}"`,
        macos:
          `/Applications/GLPI-Agent/bin/glpi-agent --version | grep -q '${pattern}' || ` +
          `(nohup /bin/sh -c "sleep 30; ${this.shellUpdate}" >/dev/null 2>&1 &)`,
      };
    },
  },
  methods: {
    show(enrollment, outdatedCount) {
      this.enrollment = enrollment;
      this.outdatedCount = outdatedCount;
      this.isShown = true;
    },
  },
};
</script>

<style scoped lang="scss">
@import "../styles/carbon-utils";

.mg-bottom-sm {
  margin-bottom: $spacing-03;
}

.mg-bottom-md {
  margin-bottom: $spacing-05;
}

.full-width,
.update-tabs ::v-deep .bx--snippet,
.update-tabs ::v-deep .bx--tabs__nav-item {
  max-width: none;
}
</style>
