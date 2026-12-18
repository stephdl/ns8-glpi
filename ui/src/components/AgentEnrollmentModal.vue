<!--
  Copyright (C) 2026 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <NsModal size="large" :visible="isShown" @modal-hidden="hide">
    <template slot="title">{{
      keyName
        ? $t("agents.enrollment_title_key", { name: keyName })
        : $t("agents.enrollment_title")
    }}</template>
    <template slot="content">
      <template v-if="enrollment && !secret">
        <NsInlineNotification
          v-if="!isConfirmingRegenerate"
          kind="info"
          :title="$t('agents.secret_hidden_title')"
          :description="$t('agents.secret_hidden_description')"
          :actionLabel="$t('agents.regenerate')"
          @action="isConfirmingRegenerate = true"
          :showCloseButton="false"
          class="full-width"
        />
        <NsInlineNotification
          v-else
          kind="warning"
          :title="$t('agents.regenerate_confirm_title')"
          :description="$t('agents.regenerate_confirm_description')"
          :actionLabel="$t('agents.regenerate_confirm')"
          @action="regenerate"
          :showCloseButton="false"
          :loadingAction="loading.regenerate"
          class="full-width"
        />
        <NsInlineNotification
          v-if="error.regenerate"
          kind="error"
          :title="$t('action.regenerate-agent-credentials')"
          :description="error.regenerate"
          :showCloseButton="false"
          class="full-width"
        />
      </template>
      <template v-if="enrollment && secret">
        <NsInlineNotification
          kind="warning"
          :title="$t('agents.enrollment_secret_title')"
          :description="$t('agents.enrollment_secret_description')"
          :showCloseButton="false"
          class="full-width"
        />
        <NsTextInput
          v-model.trim="tag"
          :label="$t('agents.tag')"
          :helper-text="$t('agents.tag_helper')"
          class="tag-input"
        />
        <NsInlineNotification
          v-if="!enrollment.lets_encrypt"
          kind="warning"
          :title="$t('agents.certificate_title')"
          :description="$t('agents.certificate_description')"
          :showCloseButton="false"
          class="full-width"
        />
        <div v-if="!enrollment.lets_encrypt" class="bx--label">
          {{ $t("agents.certificate_check") }}
        </div>
        <cv-radio-group
          v-if="!enrollment.lets_encrypt"
          vertical
          class="certificate-choice"
        >
          <cv-radio-button
            name="certificate"
            :label="$t('agents.certificate_pin')"
            value="pin"
            v-model="certificateMode"
            :disabled="!enrollment.ssl_fingerprint"
          />
          <cv-radio-button
            name="certificate"
            :label="$t('agents.certificate_skip')"
            value="skip"
            v-model="certificateMode"
          />
        </cv-radio-group>
        <NsTabs
          :container="false"
          :aria-label="$t('agents.os_tabs')"
          class="enrollment-tabs"
        >
          <cv-tab
            v-for="(tab, index) in osTabs"
            :key="tab.id"
            :id="tab.id"
            :label="$t(tab.label)"
            :selected="index === 0"
          >
            <p class="tab-hint">{{ $t(tab.hint) }}</p>
            <NsCodeSnippet
              :copyTooltip="$t('agents.copy')"
              :copyFeedback="$t('agents.copied')"
              :feedbackAriaLabel="$t('agents.copied')"
              :expanded="true"
              :hideExpandButton="true"
              :wrapText="true"
              >{{ commands[tab.id] }}</NsCodeSnippet
            >
          </cv-tab>
        </NsTabs>
        <p class="facts-caption">{{ $t("agents.details_intro") }}</p>
        <dl class="enrollment-facts">
          <dt>{{ $t("agents.server_url") }}</dt>
          <dd>
            <code>{{ agentServerUrl }}</code>
          </dd>
          <template v-if="credentials.clientId">
            <dt>{{ $t("agents.client_id") }}</dt>
            <dd>
              <code>{{ credentials.clientId }}</code>
            </dd>
            <dt>{{ $t("agents.client_secret") }}</dt>
            <dd>
              <code>{{ credentials.clientSecret }}</code>
            </dd>
          </template>
          <template v-if="credentials.user">
            <dt>{{ $t("agents.basic_login") }}</dt>
            <dd>
              <code>{{ credentials.user }}</code>
            </dd>
            <dt>{{ $t("agents.basic_password") }}</dt>
            <dd>
              <code>{{ credentials.password }}</code>
            </dd>
          </template>
          <dt>{{ $t("agents.agent_version") }}</dt>
          <dd>
            <code>{{ agentVersion }}</code>
          </dd>
        </dl>
      </template>
    </template>
    <template slot="secondary-button">{{ core.$t("common.close") }}</template>
  </NsModal>
</template>

<script>
import { mapState } from "vuex";
import { TaskService, UtilService } from "@nethserver/ns8-ui-lib";
import ModuleTask from "@/mixins/moduleTask";
import { GLPI_AGENT_VERSION } from "@/agentVersion";

const RELEASES_URL =
  "https://github.com/glpi-project/glpi-agent/releases/download";

// One msiexec property in the single-quoted PowerShell format string of the command.
// msiexec doubles a quote inside a quoted value, PowerShell doubles a single quote, -f doubles braces
function msiProperty(name, value) {
  const quoted = '"' + String(value).replace(/"/g, '""') + '"';
  return `${name}=${quoted}`
    .replace(/'/g, "''")
    .replace(/{/g, "{{")
    .replace(/}/g, "}}");
}

export default {
  name: "AgentEnrollmentModal",
  mixins: [TaskService, UtilService, ModuleTask],
  data() {
    return {
      isShown: false,
      enrollment: null,
      key: null,
      // Only right after a creation or a regeneration: secrets are never read back
      secret: null,
      isConfirmingRegenerate: false,
      tag: "",
      loading: { regenerate: false },
      error: { regenerate: "" },
      certificateMode: "pin",
      agentVersion: GLPI_AGENT_VERSION,
      osTabs: [
        {
          id: "windows",
          label: "agents.tab_windows",
          hint: "agents.hint_windows",
        },
        { id: "linux", label: "agents.tab_linux", hint: "agents.hint_linux" },
        { id: "macos", label: "agents.tab_macos", hint: "agents.hint_macos" },
      ],
    };
  },
  computed: {
    ...mapState(["core", "instanceName"]),
    keyName() {
      return this.key ? this.key.name : "";
    },
    credentials() {
      const secret = this.secret || {};
      if (secret.client_id) {
        return {
          clientId: secret.client_id,
          clientSecret: secret.client_secret,
        };
      }
      if (secret.basic_auth_login) {
        return {
          user: secret.basic_auth_login,
          password: secret.basic_auth_password,
        };
      }
      return {};
    },
    // Deploy and collect tasks are not installed by default since agent 1.8
    withDeploy() {
      return this.enrollment.deploy_plugin.active;
    },
    // Deploy jobs come from the plugin URL only, and the plugin passes inventories on to GLPI
    agentServerUrl() {
      return this.withDeploy
        ? this.enrollment.server_url + "plugins/glpiinventory/"
        : this.enrollment.server_url;
    },
    // Agent settings shared by the three systems, in the agent.cfg syntax
    settings() {
      const settings = [["server", this.agentServerUrl]];
      if (this.tag) {
        settings.push(["tag", this.tag]);
      }
      if (this.credentials.clientId) {
        settings.push(["oauth-client-id", this.credentials.clientId]);
        settings.push(["oauth-client-secret", this.credentials.clientSecret]);
      }
      if (this.credentials.user) {
        settings.push(["user", this.credentials.user]);
        settings.push(["password", this.credentials.password]);
      }
      if (!this.enrollment.lets_encrypt) {
        if (this.certificateMode === "pin") {
          settings.push(["ssl-fingerprint", this.enrollment.ssl_fingerprint]);
        } else {
          settings.push(["no-ssl-check", "1"]);
        }
      }
      // Lets GLPI ask the agent for an inventory now, from this server only
      if (this.enrollment.server_address) {
        settings.push(["httpd-trust", this.enrollment.server_address]);
      }
      return settings;
    },
    configFile() {
      return this.settings
        .map(([name, value]) => `${name} = ${value}`)
        .join("\n");
    },
    commands() {
      if (!this.enrollment || !this.secret) {
        return {};
      }
      return {
        windows: this.windowsCommand(),
        linux: this.linuxCommand(),
        macos: this.macosCommand(),
      };
    },
  },
  methods: {
    // secret: the key with its secret, or the shared login, right after it was made
    show(enrollment, key = null, secret = null) {
      this.enrollment = enrollment;
      this.key = key;
      this.tag = key ? key.name : "";
      this.certificateMode = enrollment.ssl_fingerprint ? "pin" : "skip";
      this.isConfirmingRegenerate = false;
      this.error.regenerate = "";
      // Agents without authentication need no secret
      const needsSecret = ["client_credentials", "basic_auth"].includes(
        enrollment.auth_required
      );
      this.secret = secret || (needsSecret ? null : {});
      this.isShown = true;
    },
    regenerate() {
      this.loading.regenerate = true;
      this.error.regenerate = "";
      const fail = (message) => {
        this.error.regenerate = message;
        this.loading.regenerate = false;
      };
      this.runModuleTask({
        action: "regenerate-agent-credentials",
        data: this.key ? { id: this.key.id } : {},
        title: this.$t("agents.regenerate_task", {
          name: this.key ? this.key.name : "",
        }),
        isNotificationHidden: false,
        completed: (output) => {
          this.secret = output;
          this.loading.regenerate = false;
        },
        aborted: fail,
        failed: fail,
      });
    },
    hide() {
      // The commands hold the agent secret: do not keep them in memory
      this.isShown = false;
      this.enrollment = null;
      this.key = null;
      this.secret = null;
    },
    windowsCommand() {
      const msi = `GLPI-Agent-${this.agentVersion}-x64.msi`;
      const msiProperties = {
        server: "SERVER",
        tag: "TAG",
        "oauth-client-id": "OAUTH_CLIENT_ID",
        "oauth-client-secret": "OAUTH_CLIENT_SECRET",
        user: "USER",
        password: "PASSWORD",
        "no-ssl-check": "NO_SSL_CHECK",
        "ssl-fingerprint": "SSL_FINGERPRINT",
        "httpd-trust": "HTTPD_TRUST",
      };
      // Start-Process joins an argument array without quotes: a path or a tag with a space would split.
      // One string with every value quoted keeps them whole
      const args = ['/i "{0}"', "/quiet", "RUNNOW=1"];
      for (const [name, value] of this.settings) {
        args.push(msiProperty(msiProperties[name], value));
      }
      if (this.withDeploy) {
        args.push("ADDLOCAL=feat_DEPLOY,feat_COLLECT");
      }
      return [
        `$msi = "$env:TEMP\\${msi}"`,
        `Invoke-WebRequest -UseBasicParsing -Uri '${RELEASES_URL}/${this.agentVersion}/${msi}' -OutFile $msi`,
        `Start-Process msiexec.exe -Wait -ArgumentList ('${args.join(" ")}' -f $msi)`,
      ].join("\n");
    },
    // The installer has no OAuth option: the settings go to a conf.d file, read after agent.cfg
    linuxCommand() {
      const installer = `glpi-agent-${this.agentVersion}-linux-installer.pl`;
      const options = ["--install", "--silent"];
      if (this.withDeploy) {
        options.push("--type=deploy,collect");
      }
      // Run as root: servers often have no sudo
      return [
        // Minimal installs such as Rocky Linux have no Perl, the installer needs it
        "command -v perl >/dev/null || dnf -y install perl || apt-get -y install perl",
        `curl -fsSLO ${RELEASES_URL}/${this.agentVersion}/${installer}`,
        `perl ${installer} ${options.join(" ")}`,
        // Created private before the secret goes in
        "install -m 600 /dev/null /etc/glpi-agent/conf.d/ns8.cfg",
        "cat > /etc/glpi-agent/conf.d/ns8.cfg <<'EOF'",
        this.configFile,
        "EOF",
        "systemctl restart glpi-agent",
        "glpi-agent --force",
      ].join("\n");
    },
    macosCommand() {
      const pkg = `GLPI-Agent-${this.agentVersion}_$(uname -m).pkg`;
      return [
        `curl -fsSLO ${RELEASES_URL}/${this.agentVersion}/${pkg}`,
        `sudo installer -pkg ${pkg} -target /`,
        "sudo install -m 600 /dev/null /Applications/GLPI-Agent/etc/conf.d/ns8.cfg",
        "sudo tee /Applications/GLPI-Agent/etc/conf.d/ns8.cfg >/dev/null <<'EOF'",
        this.configFile,
        "EOF",
        "sudo launchctl kickstart -k system/com.teclib.glpi-agent",
      ].join("\n");
    },
  },
};
</script>

<style scoped lang="scss">
@import "../styles/carbon-utils";

.full-width,
.enrollment-tabs ::v-deep .bx--snippet {
  max-width: none;
}

.enrollment-tabs ::v-deep .bx--tabs__nav-item {
  max-width: none;
}

.certificate-choice {
  margin-top: $spacing-05;
}

.tag-input {
  max-width: 24rem;
  margin-bottom: $spacing-05;
}

.enrollment-tabs {
  margin-top: $spacing-05;
}

.tab-hint {
  margin-bottom: $spacing-03;
}

.facts-caption {
  margin-top: $spacing-06;
  margin-bottom: $spacing-03;
  font-size: 0.875rem;
  color: $text-02;
}

.enrollment-facts {
  display: grid;
  grid-template-columns: max-content minmax(0, 1fr);
  gap: $spacing-03 $spacing-06;
  padding: $spacing-05;
  border: 1px solid $ui-03;

  dt {
    font-weight: 600;
  }

  dd code {
    overflow-wrap: anywhere;
  }
}

// On a phone the value goes under its label
@media (max-width: 42rem) {
  .enrollment-facts {
    grid-template-columns: minmax(0, 1fr);
    row-gap: $spacing-02;

    dd {
      margin-bottom: $spacing-03;
    }
  }
}
</style>
