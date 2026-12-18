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
        <NsTextInput
          v-model.trim="httpdTrust"
          :label="$t('agents.httpd_trust')"
          :helper-text="
            $t('agents.httpd_trust_helper', {
              address: enrollment.server_address || '-',
            })
          "
          :invalid-message="
            httpdTrustInvalid ? $t('agents.httpd_trust_invalid') : ''
          "
          class="trust-input"
        />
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
          <template v-if="enrollment.ssl_fingerprint">
            <dt>{{ $t("agents.ssl_fingerprint") }}</dt>
            <dd>
              <code>{{ enrollment.ssl_fingerprint }}</code>
            </dd>
          </template>
          <template v-if="httpdTrust && !httpdTrustInvalid">
            <dt>{{ $t("agents.httpd_trust") }}</dt>
            <dd>
              <code>{{ httpdTrust }}</code>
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

// Single quotes keep a value literal in sh and PowerShell, each escapes a quote its own way
function shQuote(value) {
  return "'" + String(value).replace(/'/g, "'\\''") + "'";
}

function psQuote(value) {
  return "'" + String(value).replace(/'/g, "''") + "'";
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
      httpdTrust: "",
      loading: { regenerate: false },
      error: { regenerate: "" },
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
    // Names, IP addresses or CIDR networks, comma separated, as the agent reads them
    httpdTrustInvalid() {
      return (
        this.httpdTrust !== "" &&
        !/^[0-9A-Za-z.:/-]+(\s*,\s*[0-9A-Za-z.:/-]+)*$/.test(this.httpdTrust)
      );
    },
    // Options of the enrollment scripts, the same on every system
    options() {
      const options = [["server", this.agentServerUrl]];
      if (this.credentials.clientId) {
        options.push(["client-id", this.credentials.clientId]);
      }
      if (this.credentials.user) {
        options.push(["user", this.credentials.user]);
      }
      if (this.tag) {
        options.push(["tag", this.tag]);
      }
      // Trusted besides the normal check: a Let's Encrypt certificate still passes
      if (this.enrollment.ssl_fingerprint) {
        options.push(["fingerprint", this.enrollment.ssl_fingerprint]);
      }
      // Lets GLPI ask the agent for an inventory now, from these addresses only
      if (this.httpdTrust && !this.httpdTrustInvalid) {
        options.push(["httpd-trust", this.httpdTrust]);
      }
      options.push(["version", this.agentVersion]);
      return options;
    },
    agentSecret() {
      return this.credentials.clientSecret || this.credentials.password || "";
    },
    commands() {
      if (!this.enrollment || !this.secret) {
        return {};
      }
      return {
        windows: this.windowsCommand(),
        linux: this.shellCommand(false),
        macos: this.shellCommand(true),
      };
    },
  },
  methods: {
    // secret: the key with its secret, or the shared login, right after it was made
    show(enrollment, key = null, secret = null) {
      this.enrollment = enrollment;
      this.key = key;
      this.tag = key ? key.name : "";
      // The agent resolves a name again every minute: it follows an address change, an IP does not
      this.httpdTrust = new URL(enrollment.server_url).hostname;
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
    // The secret goes through the environment, so it does not show in the process list
    shellCommand(sudo) {
      const args = this.options.map(
        ([name, value]) => `--${name} ${shQuote(value)}`
      );
      if (this.withDeploy) {
        args.push("--deploy");
      }
      const download = `curl -fsSL ${this.enrollment.scripts_url}/enroll.sh`;
      const run = `sh -s -- ${args.join(" ")}`;
      if (!this.agentSecret) {
        return `${download} \\\n    | ${sudo ? "sudo " : ""}${run}`;
      }
      const secret = shQuote(this.agentSecret);
      if (!sudo) {
        // An assignment before a command goes to its environment, not to its arguments
        return `${download} \\\n    | GLPI_AGENT_SECRET=${secret} ${run}`;
      }
      // "sudo VAR=value" would put the secret in the arguments of sudo, readable with ps.
      // Exported by the shell builtin, it reaches sh through the environment only
      return (
        `export GLPI_AGENT_SECRET=${secret}\n` +
        `${download} \\\n    | sudo --preserve-env=GLPI_AGENT_SECRET ${run}\n` +
        "unset GLPI_AGENT_SECRET"
      );
    },
    windowsCommand() {
      const names = {
        server: "-Server",
        "client-id": "-ClientId",
        user: "-User",
        tag: "-Tag",
        fingerprint: "-Fingerprint",
        "httpd-trust": "-HttpdTrust",
        version: "-Version",
      };
      const args = this.options.map(
        ([name, value]) => `${names[name]} ${psQuote(value)}`
      );
      if (this.withDeploy) {
        args.push("-Deploy");
      }
      const script = `& ([scriptblock]::Create((irm ${this.enrollment.scripts_url}/enroll.ps1))) ${args.join(" ")}`;
      if (!this.agentSecret) {
        return script;
      }
      // Set inside the block, so a failed download does not leave the secret in the session
      return (
        `& { $env:GLPI_AGENT_SECRET=${psQuote(this.agentSecret)}; try { ${script} } ` +
        "finally { Remove-Item Env:GLPI_AGENT_SECRET -ErrorAction SilentlyContinue } }"
      );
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

.tag-input,
.trust-input {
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
