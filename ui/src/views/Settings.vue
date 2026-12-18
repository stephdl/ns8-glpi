<!--
  Copyright (C) 2026 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <cv-grid fullWidth>
    <cv-row>
      <cv-column class="page-title">
        <h2>{{ $t("settings.title") }}</h2>
        <div class="title-description">
          {{ $t("settings.description") }}
        </div>
      </cv-column>
    </cv-row>
    <cv-row v-if="error.getConfiguration">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.get-configuration')"
          :description="error.getConfiguration"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="error.getStatus">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.get-status')"
          :description="error.getStatus"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="isRouteMissing">
      <cv-column>
        <NsInlineNotification
          kind="warning"
          :title="$t('settings.no_route_title')"
          :description="$t('settings.no_route_description')"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <cv-form @submit.prevent="configureModule">
          <!-- web access -->
          <cv-tile light class="settings-section">
            <div class="section-intro">
              <h3>{{ $t("settings.web_access") }}</h3>
              <p>{{ $t("settings.web_access_description") }}</p>
            </div>
            <div class="section-body">
              <NsTextInput
                :label="$t('settings.glpi_fqdn')"
                placeholder="glpi.example.org"
                v-model.trim="host"
                :helper-text="
                  isHostLocked
                    ? $tc('settings.host_used_by_agents', agentsCount, {
                        count: agentsCount,
                      })
                    : ''
                "
                :invalid-message="$t(error.host)"
                :disabled="stillLoading || isHostLocked"
                class="maxwidth"
                ref="host"
              />
              <NsButton
                v-if="isHostLocked"
                type="button"
                kind="ghost"
                :icon="Edit20"
                :disabled="stillLoading"
                @click="isHostModalShown = true"
                class="mg-bottom"
                >{{ $t("settings.change_host") }}</NsButton
              >
              <NsInlineNotification
                v-if="isHostUnlocked"
                kind="warning"
                :title="$t('settings.host_unlocked_title')"
                :description="$t('settings.host_unlocked_description')"
                :showCloseButton="false"
                class="maxwidth"
              />
              <NsToggle
                value="letsEncrypt"
                :label="core.$t('apps_lets_encrypt.request_https_certificate')"
                v-model="isLetsEncryptEnabled"
                :disabled="stillLoading"
                class="mg-bottom"
              >
                <template #tooltip>
                  <div class="mg-bottom-sm">
                    {{ core.$t("apps_lets_encrypt.lets_encrypt_tips") }}
                  </div>
                  <div class="mg-bottom-sm">
                    <cv-link @click="goToCertificates">
                      {{ core.$t("apps_lets_encrypt.go_to_tls_certificates") }}
                    </cv-link>
                  </div>
                </template>
                <template slot="text-left">{{
                  $t("settings.disabled")
                }}</template>
                <template slot="text-right">{{
                  $t("settings.enabled")
                }}</template>
              </NsToggle>
              <NsInlineNotification
                v-if="isLetsEncryptCurrentlyEnabled && !isLetsEncryptEnabled"
                kind="warning"
                :title="
                  core.$t('apps_lets_encrypt.lets_encrypt_disabled_warning')
                "
                :description="
                  core.$t(
                    'apps_lets_encrypt.lets_encrypt_disabled_warning_description',
                    {
                      node: status.node_ui_name
                        ? status.node_ui_name
                        : status.node,
                    }
                  )
                "
                :showCloseButton="false"
                class="maxwidth"
              />
              <NsInlineNotification
                v-if="validationErrorDetails.length"
                kind="error"
                :title="core.$t('apps_lets_encrypt.cannot_obtain_certificate')"
                :showCloseButton="false"
                class="maxwidth"
              >
                <template #description>
                  <div class="flex flex-col gap-2">
                    <div
                      v-for="(detail, index) in validationErrorDetails"
                      :key="index"
                    >
                      {{ detail }}
                    </div>
                  </div>
                </template>
              </NsInlineNotification>
            </div>
          </cv-tile>

          <!-- general -->
          <cv-tile light class="settings-section">
            <div class="section-intro">
              <h3>{{ $t("settings.general") }}</h3>
              <p>{{ $t("settings.general_description") }}</p>
            </div>
            <div class="section-body">
              <NsComboBox
                v-model="language"
                :title="$t('settings.language')"
                :label="$t('settings.choose_language')"
                :options="languageOptions"
                :autoFilter="true"
                :autoHighlight="true"
                :invalid-message="$t(error.language)"
                :disabled="stillLoading"
                :helper-text="$t('settings.language_helper')"
                class="mg-bottom maxwidth"
                ref="language"
              />
              <NsTextInput
                :label="$t('settings.mail_from')"
                :placeholder="mailFromPlaceholder"
                v-model.trim="mailFrom"
                :helper-text="
                  smarthost.enabled
                    ? $t('settings.mail_from_helper_smarthost', {
                        host: smarthost.host,
                      })
                    : $t('settings.mail_from_helper')
                "
                :invalid-message="$t(error.mail_from)"
                :disabled="stillLoading"
                class="maxwidth"
                ref="mail_from"
              />
              <NsInlineNotification
                v-if="!loading.getConfiguration && !smarthost.enabled"
                kind="warning"
                :title="$t('settings.smarthost_disabled_title')"
                :description="$t('settings.smarthost_disabled_description')"
                :actionLabel="$t('settings.go_to_smarthost')"
                @action="goToSmarthost"
                :showCloseButton="false"
                class="maxwidth"
              />
            </div>
          </cv-tile>

          <!-- local administrator -->
          <cv-tile light class="settings-section">
            <div class="section-intro">
              <h3>{{ $t("settings.admin_account") }}</h3>
              <p v-if="!loading.getConfiguration">
                {{
                  isAdminPasswordSet
                    ? $t("settings.admin_account_info_set")
                    : $t("settings.admin_account_info_first")
                }}
              </p>
            </div>
            <div class="section-body">
              <div
                v-if="isAdminPasswordSet && !isChangePassword"
                class="mg-bottom"
              >
                <div class="bx--label">{{ $t("settings.admin_password") }}</div>
                <div class="password-row">
                  <span aria-hidden="true">••••••••</span>
                  <NsButton
                    type="button"
                    kind="ghost"
                    :icon="Password20"
                    :disabled="stillLoading"
                    @click="startPasswordChange"
                    >{{ $t("settings.change_admin_password") }}</NsButton
                  >
                </div>
              </div>
              <template v-if="isPasswordActive">
                <NsPasswordInput
                  key="adminPassword"
                  v-model="adminPassword"
                  :newPasswordLabel="$t('settings.admin_password')"
                  :confirmPasswordLabel="$t('settings.admin_password_confirm')"
                  :newPasswordInvalidMessage="$t(error.admin_password)"
                  :confirmPasswordInvalidMessage="
                    $t(error.admin_password_confirm)
                  "
                  :passwordHideLabel="core.$t('password.hide_password')"
                  :passwordShowLabel="core.$t('password.show_password')"
                  :lengthLabel="core.$t('password.long_enough')"
                  :lowercaseLabel="core.$t('password.lowercase_letter')"
                  :uppercaseLabel="core.$t('password.uppercase_letter')"
                  :numberLabel="core.$t('password.number')"
                  :symbolLabel="core.$t('password.symbol')"
                  :equalLabel="core.$t('password.equal')"
                  :focus="focusPasswordField"
                  :minLength="8"
                  :disabled="stillLoading"
                  @passwordValidation="onAdminPasswordValidation"
                  class="mg-bottom maxwidth"
                />
                <NsButton
                  v-if="isAdminPasswordSet"
                  type="button"
                  kind="ghost"
                  :disabled="stillLoading"
                  @click="isChangePassword = false"
                  >{{ $t("settings.cancel_password_change") }}</NsButton
                >
              </template>
            </div>
          </cv-tile>

          <!-- domain users -->
          <cv-tile light class="settings-section">
            <div class="section-intro">
              <h3>{{ $t("settings.authentication") }}</h3>
              <p>{{ $t("settings.authentication_description") }}</p>
            </div>
            <div class="section-body">
              <NsInlineNotification
                v-if="!loading.getConfiguration && !userDomainOptions.length"
                kind="info"
                :title="$t('settings.no_user_domain_title')"
                :description="$t('settings.no_user_domain_description')"
                :actionLabel="$t('settings.go_to_domains')"
                @action="goToDomains"
                :showCloseButton="false"
                class="maxwidth"
              />
              <template v-else>
                <div class="mg-bottom">
                  <NsToggle
                    value="ldapEnabled"
                    :label="$t('settings.ldap_authentication')"
                    v-model="isLdapEnabled"
                    :disabled="stillLoading"
                  >
                    <template slot="text-left">{{
                      $t("settings.disabled")
                    }}</template>
                    <template slot="text-right">{{
                      $t("settings.enabled")
                    }}</template>
                  </NsToggle>
                  <div class="bx--form__helper-text">
                    {{ $t("settings.ldap_authentication_helper") }}
                  </div>
                </div>
                <template v-if="isLdapEnabled">
                  <NsComboBox
                    v-model="userDomain"
                    :title="$t('settings.user_domain')"
                    :label="$t('settings.choose_user_domain')"
                    :options="userDomainOptions"
                    :autoFilter="true"
                    :autoHighlight="true"
                    :invalid-message="$t(error.user_domain)"
                    :helper-text="$t('settings.user_domain_helper')"
                    :disabled="stillLoading"
                    class="mg-bottom maxwidth"
                    ref="user_domain"
                  />
                  <NsComboBox
                    :key="adminGroupComboKey"
                    v-model="adminGroup"
                    :title="$t('settings.admin_group')"
                    :label="
                      loading.listDomainGroups
                        ? $t('common.loading')
                        : $t('settings.choose_admin_group')
                    "
                    :options="adminGroupOptions"
                    :autoFilter="true"
                    :autoHighlight="true"
                    :invalid-message="$t(error.admin_group)"
                    :helper-text="$t('settings.admin_group_helper')"
                    :disabled="
                      stillLoading || loading.listDomainGroups || !userDomain
                    "
                    class="mg-bottom maxwidth"
                    ref="admin_group"
                  />
                  <NsInlineNotification
                    v-if="error.listDomainGroups"
                    kind="error"
                    :title="$t('action.list-domain-groups')"
                    :description="error.listDomainGroups"
                    :showCloseButton="false"
                    class="maxwidth"
                  />
                  <div class="mg-bottom">
                    <NsToggle
                      value="ldapSync"
                      :label="$t('settings.ldap_sync')"
                      v-model="isLdapSyncEnabled"
                      :disabled="stillLoading"
                    >
                      <template slot="text-left">{{
                        $t("settings.disabled")
                      }}</template>
                      <template slot="text-right">{{
                        $t("settings.enabled")
                      }}</template>
                    </NsToggle>
                    <div class="bx--form__helper-text">
                      {{ $t("settings.ldap_sync_helper") }}
                    </div>
                  </div>
                </template>
              </template>
            </div>
          </cv-tile>

          <!-- agents -->
          <cv-tile light class="settings-section">
            <div class="section-intro">
              <h3>{{ $t("settings.agents") }}</h3>
              <p>{{ $t("settings.agents_description") }}</p>
              <cv-link @click="goToAppPage(instanceName, 'enrollment')">
                {{ $t("settings.go_to_enrollment") }}
              </cv-link>
            </div>
            <div class="section-body">
              <fieldset class="mg-bottom">
                <legend class="bx--label">
                  {{ $t("settings.inventory") }}
                </legend>
                <cv-radio-group>
                  <cv-radio-button
                    v-for="state in ['enabled', 'disabled', 'unmanaged']"
                    :key="'inventory-' + state"
                    name="inventory"
                    :label="radioLabel(state)"
                    :value="state"
                    v-model="inventory"
                    :disabled="stillLoading"
                  />
                </cv-radio-group>
                <div class="bx--form__helper-text">
                  {{ $t("settings.inventory_helper_" + inventory) }}
                </div>
              </fieldset>
              <template v-if="inventory === 'enabled'">
                <cv-select
                  v-model="inventoryAuth"
                  :label="$t('settings.inventory_auth')"
                  :helper-text="
                    $t('settings.inventory_auth_helper_' + inventoryAuth)
                  "
                  :disabled="stillLoading"
                  class="mg-bottom maxwidth"
                >
                  <cv-select-option
                    v-for="auth in ['client_credentials', 'basic_auth', 'none']"
                    :key="'auth-' + auth"
                    :value="auth"
                    >{{
                      $t("settings.inventory_auth_option_" + auth)
                    }}</cv-select-option
                  >
                </cv-select>
                <NsInlineNotification
                  v-if="inventoryAuth === 'none'"
                  kind="warning"
                  :title="$t('settings.inventory_auth_none_title')"
                  :description="$t('settings.inventory_auth_none_description')"
                  :showCloseButton="false"
                  class="maxwidth"
                />
              </template>
              <fieldset class="mg-bottom">
                <legend class="bx--label">{{ $t("settings.deploy") }}</legend>
                <cv-radio-group>
                  <cv-radio-button
                    v-for="state in ['enabled', 'disabled', 'unmanaged']"
                    :key="'deploy-' + state"
                    name="deploy"
                    :label="radioLabel(state)"
                    :value="state"
                    v-model="deploy"
                    :disabled="
                      stillLoading ||
                      (state === 'enabled' && !!deployBlockedReason)
                    "
                  />
                </cv-radio-group>
                <div class="bx--form__helper-text">
                  {{
                    deployBlockedReason
                      ? $t("settings." + deployBlockedReason)
                      : $t("settings.deploy_helper_" + deploy)
                  }}
                </div>
              </fieldset>
              <NsInlineNotification
                v-if="error.deploy"
                kind="error"
                :title="$t('settings.deploy')"
                :description="error.deploy"
                :showCloseButton="false"
                class="maxwidth"
              />
              <NsInlineNotification
                v-if="deploy === 'enabled'"
                kind="warning"
                :title="$t('settings.deploy_enabled_title')"
                :description="$t('settings.deploy_enabled_warning')"
                :showCloseButton="false"
                class="maxwidth"
              />
            </div>
          </cv-tile>

          <NsInlineNotification
            v-if="error.configureModule"
            kind="error"
            :title="$t('action.configure-module')"
            :description="error.configureModule"
            :showCloseButton="false"
          />
          <div class="save-bar">
            <NsButton
              kind="primary"
              :icon="Save20"
              :loading="loading.configureModule"
              :disabled="stillLoading"
              >{{ $t("settings.save") }}</NsButton
            >
          </div>
        </cv-form>
      </cv-column>
    </cv-row>
    <NsModal
      size="default"
      kind="danger"
      :visible="isHostModalShown"
      @modal-hidden="isHostModalShown = false"
      @primary-click="unlockHost"
    >
      <template slot="title">{{ $t("settings.host_modal_title") }}</template>
      <template slot="content">
        <p class="mg-bottom-md">
          {{
            $tc("settings.host_change_cuts_agents", agentsCount, {
              count: agentsCount,
              host: configuredHost,
            })
          }}
        </p>
        <p>{{ $t("settings.host_modal_lets_encrypt") }}</p>
      </template>
      <template slot="secondary-button">{{
        core.$t("common.cancel")
      }}</template>
      <template slot="primary-button">{{
        $t("settings.change_host")
      }}</template>
    </NsModal>
  </cv-grid>
</template>

<script>
import to from "await-to-js";
import { mapState } from "vuex";
import {
  QueryParamService,
  UtilService,
  TaskService,
  IconService,
  PageTitleService,
} from "@nethserver/ns8-ui-lib";

const LANGUAGES = {
  en_GB: "English (United Kingdom)",
  en_US: "English (United States)",
  fr_FR: "Français",
  it_IT: "Italiano",
  es_ES: "Español",
  de_DE: "Deutsch",
  pt_PT: "Português",
  pt_BR: "Português do Brasil",
  nl_NL: "Nederlands",
};

export default {
  name: "Settings",
  mixins: [
    TaskService,
    IconService,
    UtilService,
    QueryParamService,
    PageTitleService,
  ],
  pageTitle() {
    return this.$t("settings.title") + " - " + this.appName;
  },
  data() {
    return {
      q: {
        page: "settings",
      },
      status: {},
      validationErrorDetails: [],
      urlCheckInterval: null,
      host: "",
      configuredHost: "",
      isLetsEncryptEnabled: false,
      isLetsEncryptCurrentlyEnabled: false,
      isRouteConfigured: true,
      // empty until the configuration loads: NsComboBox shows the label only when the value changes
      language: "",
      adminPassword: "",
      isAdminPasswordSet: false,
      isChangePassword: false,
      adminPasswordValidation: null,
      focusPasswordField: { element: "" },
      isLdapEnabled: false,
      userDomain: "",
      userDomains: [],
      adminGroup: "",
      domainGroups: [],
      adminGroupComboKey: 0,
      isLdapSyncEnabled: true,
      smarthost: { enabled: false, host: "" },
      mailFrom: "",
      inventory: "unmanaged",
      agentsCount: 0,
      isHostUnlocked: false,
      isHostModalShown: false,
      inventoryAuth: "client_credentials",
      deploy: "unmanaged",
      loading: {
        getConfiguration: false,
        configureModule: false,
        getStatus: false,
        listDomainGroups: false,
      },
      error: {
        getConfiguration: "",
        configureModule: "",
        getStatus: "",
        listDomainGroups: "",
        host: "",
        lets_encrypt: "",
        language: "",
        admin_password: "",
        admin_password_confirm: "",
        user_domain: "",
        admin_group: "",
        ldap_sync: "",
        mail_from: "",
        deploy: "",
      },
    };
  },
  computed: {
    ...mapState(["instanceName", "core", "appName"]),
    // Agents keep the host name: changing it cuts them all off. The certificate may change, see the enrollment scripts
    isHostLocked() {
      return this.agentsCount > 0 && !this.isHostUnlocked;
    },
    stillLoading() {
      return (
        this.loading.getConfiguration ||
        this.loading.configureModule ||
        this.loading.getStatus
      );
    },
    isPasswordActive() {
      // before the configuration loads every instance looks unconfigured
      if (this.loading.getConfiguration) {
        return false;
      }
      return !this.isAdminPasswordSet || this.isChangePassword;
    },
    isRouteMissing() {
      // a first configuration has no route yet: only a saved host without route means a clone
      return (
        !this.loading.getConfiguration &&
        this.configuredHost &&
        !this.isRouteConfigured
      );
    },
    languageOptions() {
      return Object.entries(LANGUAGES).map(([value, label]) => ({
        name: value,
        label,
        value,
      }));
    },
    userDomainOptions() {
      return this.userDomains.map((domain) => ({
        name: domain,
        label: domain,
        value: domain,
      }));
    },
    adminGroupOptions() {
      // keep the saved group selectable even if the list cannot be loaded
      const groups = new Set(this.domainGroups);
      if (this.adminGroup) {
        groups.add(this.adminGroup);
      }
      return [...groups].sort().map((group) => ({
        name: group,
        label: group,
        value: group,
      }));
    },
    // the backend refuses deploy without inventory or authentication; unmanaged inventory is checked there
    deployBlockedReason() {
      if (this.inventory === "disabled") {
        return "deploy_requires_inventory";
      }
      if (this.inventory === "enabled" && this.inventoryAuth === "none") {
        return "deploy_requires_authentication";
      }
      return "";
    },
    mailFromPlaceholder() {
      return "noreply@" + (this.host || "glpi.example.org");
    },
  },
  watch: {
    deployBlockedReason(reason) {
      if (reason && this.deploy === "enabled") {
        this.deploy = "disabled";
      }
    },
    adminPassword() {
      this.error.admin_password = "";
      this.error.admin_password_confirm = "";
    },
    isChangePassword() {
      this.adminPassword = "";
      this.error.admin_password = "";
      this.error.admin_password_confirm = "";
    },
    userDomain(newDomain, oldDomain) {
      if (newDomain === oldDomain) {
        return;
      }
      if (oldDomain) {
        this.adminGroup = "";
      }
      this.listDomainGroups();
    },
  },
  created() {
    this.getConfiguration();
    this.getStatus();
  },
  beforeRouteEnter(to, from, next) {
    next((vm) => {
      vm.watchQueryData(vm);
      vm.urlCheckInterval = vm.initUrlBindingForApp(vm, vm.q.page);
    });
  },
  beforeRouteLeave(to, from, next) {
    clearInterval(this.urlCheckInterval);
    next();
  },
  methods: {
    goToCertificates() {
      this.core.$router.push("/settings/tls-certificates");
    },
    goToSmarthost() {
      this.core.$router.push("/settings/smarthost");
    },
    goToDomains() {
      this.core.$router.push("/domains");
    },
    radioLabel(state) {
      return state === "unmanaged"
        ? this.$t("settings.managed_in_glpi")
        : this.$t("settings." + state);
    },
    unlockHost() {
      this.isHostUnlocked = true;
      this.isHostModalShown = false;
      this.$nextTick(() => this.focusElement("host"));
    },
    startPasswordChange() {
      this.isChangePassword = true;
      this.$nextTick(() => {
        this.focusPasswordField = { element: "newPassword" };
      });
    },
    onAdminPasswordValidation(validation) {
      this.adminPasswordValidation = validation;
    },
    async getStatus() {
      this.loading.getStatus = true;
      this.error.getStatus = "";
      const taskAction = "get-status";
      const eventId = this.getUuid();
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.getStatusAborted
      );
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.getStatusCompleted
      );
      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];
      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.getStatus = this.getErrorMessage(err);
        this.loading.getStatus = false;
        return;
      }
    },
    getStatusAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.getStatus = this.$t("error.generic_error");
      this.loading.getStatus = false;
    },
    getStatusCompleted(taskContext, taskResult) {
      this.status = taskResult.output;
      this.loading.getStatus = false;
    },
    async getConfiguration() {
      this.loading.getConfiguration = true;
      this.error.getConfiguration = "";
      const taskAction = "get-configuration";
      const eventId = this.getUuid();
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.getConfigurationAborted
      );
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.getConfigurationCompleted
      );
      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];
      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.getConfiguration = this.getErrorMessage(err);
        this.loading.getConfiguration = false;
        return;
      }
    },
    getConfigurationAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.getConfiguration = this.$t("error.generic_error");
      this.loading.getConfiguration = false;
    },
    getConfigurationCompleted(taskContext, taskResult) {
      const config = taskResult.output;
      this.host = config.host;
      this.configuredHost = config.host;
      this.isLetsEncryptEnabled = config.lets_encrypt;
      this.isLetsEncryptCurrentlyEnabled = config.lets_encrypt;
      this.isRouteConfigured = config.route_configured;
      this.language = config.language;
      this.isAdminPasswordSet = config.admin_password_set;
      this.userDomains = config.user_domains_list;
      // a deleted domain would block every save, show it as disabled
      const hasDomain = config.user_domains_list.includes(config.user_domain);
      this.isLdapEnabled = hasDomain;
      // the admin group must be set before the domain watcher fires
      this.adminGroup = config.admin_group;
      this.userDomain = hasDomain ? config.user_domain : "";
      this.isLdapSyncEnabled = hasDomain ? config.ldap_sync : true;
      this.smarthost = config.smarthost;
      this.mailFrom = config.mail_from;
      this.inventory = config.inventory;
      this.agentsCount = config.agents_count;
      this.isHostUnlocked = false;
      this.inventoryAuth = config.inventory_auth;
      this.deploy = config.deploy;
      this.isChangePassword = false;
      this.adminPassword = "";

      this.loading.getConfiguration = false;
      this.focusElement("host");
    },
    async listDomainGroups() {
      this.domainGroups = [];
      this.error.listDomainGroups = "";
      if (!this.userDomain) {
        return;
      }
      this.loading.listDomainGroups = true;
      const taskAction = "list-domain-groups";
      const eventId = this.getUuid();
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.listDomainGroupsAborted
      );
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.listDomainGroupsCompleted
      );
      const res = await to(
        this.createClusterTaskForApp({
          action: taskAction,
          data: { domain: this.userDomain },
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];
      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.listDomainGroups = this.getErrorMessage(err);
        this.loading.listDomainGroups = false;
        return;
      }
    },
    listDomainGroupsAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.listDomainGroups = this.$t("error.generic_error");
      this.loading.listDomainGroups = false;
    },
    listDomainGroupsCompleted(taskContext, taskResult) {
      // ignore a late answer for a domain that is no longer selected
      if (taskContext.data.domain !== this.userDomain) {
        return;
      }
      this.domainGroups = taskResult.output.groups.map((g) => g.group);
      // NsComboBox does not refresh its selection when options change
      this.adminGroupComboKey++;
      this.loading.listDomainGroups = false;
    },
    validateConfigureModule() {
      this.clearErrors(this);
      this.validationErrorDetails = [];
      let isValidationOk = true;

      const fail = (field, message, focus = true) => {
        this.error[field] = message;
        if (isValidationOk && focus) {
          this.focusElement(field);
        }
        isValidationOk = false;
      };

      if (!this.host) {
        fail("host", "common.required");
      }
      if (!this.language) {
        fail("language", "common.required");
      }
      if (this.isPasswordActive) {
        const v = this.adminPasswordValidation;
        const isStrong =
          v &&
          v.isLengthOk &&
          v.isLowercaseOk &&
          v.isUppercaseOk &&
          v.isNumberOk &&
          v.isSymbolOk;
        if (!isStrong) {
          fail("admin_password", "settings.admin_password_too_weak", false);
          this.focusPasswordField = { element: "newPassword" };
        } else if (!v.isEqualOk) {
          fail(
            "admin_password_confirm",
            "settings.admin_password_mismatch",
            false
          );
          this.focusPasswordField = { element: "confirmPassword" };
        }
      }
      if (this.isLdapEnabled && !this.userDomain) {
        fail("user_domain", "common.required");
      }
      return isValidationOk;
    },
    configureModuleValidationFailed(validationErrors) {
      this.loading.configureModule = false;
      let focusAlreadySet = false;
      for (const validationError of validationErrors) {
        const param = validationError.parameter;
        if (validationError.details) {
          this.validationErrorDetails = validationError.details
            .split("\n")
            .filter((detail) => detail.trim() !== "");
        } else {
          this.error[param] = this.$t("settings." + validationError.error);
          if (!focusAlreadySet) {
            if (param === "admin_password") {
              this.focusPasswordField = { element: "newPassword" };
            } else if (this.$refs[param]) {
              // A radio group such as deploy has no field to focus
              this.focusElement(param);
            }
            focusAlreadySet = true;
          }
        }
      }
    },
    async configureModule() {
      if (!this.validateConfigureModule()) {
        return;
      }

      this.loading.configureModule = true;
      const taskAction = "configure-module";
      const eventId = this.getUuid();
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.configureModuleAborted
      );
      this.core.$root.$once(
        `${taskAction}-validation-failed-${eventId}`,
        this.configureModuleValidationFailed
      );
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.configureModuleCompleted
      );

      const ldap = this.isLdapEnabled;
      const data = {
        host: this.host,
        lets_encrypt: this.isLetsEncryptEnabled,
        language: this.language,
        user_domain: ldap ? this.userDomain : "",
        admin_group: ldap ? this.adminGroup || "" : "",
        ldap_sync: ldap && this.isLdapSyncEnabled,
        mail_from: this.mailFrom,
        inventory: this.inventory,
        inventory_auth: this.inventoryAuth,
        deploy: this.deploy,
      };
      if (this.isPasswordActive) {
        data.admin_password = this.adminPassword;
      }

      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          data,
          extra: {
            title: this.$t("settings.instance_configuration", {
              instance: this.instanceName,
            }),
            description: this.$t("settings.configuring"),
            eventId,
          },
        })
      );
      const err = res[0];
      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.configureModule = this.getErrorMessage(err);
        this.loading.configureModule = false;
        return;
      }
    },
    configureModuleAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.configureModule = this.$t("error.generic_error");
      this.loading.configureModule = false;
    },
    configureModuleCompleted() {
      this.loading.configureModule = false;
      this.getConfiguration();
    },
  },
};
</script>

<style scoped lang="scss">
@import "../styles/carbon-utils";
.mg-bottom {
  margin-bottom: $spacing-06;
}

.mg-bottom-md {
  margin-bottom: $spacing-05;
}

.mg-top {
  margin-top: $spacing-07;
}

.maxwidth {
  max-width: 38rem;
}

.settings-section {
  display: flex;
  flex-wrap: wrap;
  gap: $spacing-05 $spacing-09;
  margin-bottom: $spacing-07;
  padding: $spacing-07;
}

.section-intro {
  flex: 1 1 15rem;

  h3 {
    margin-bottom: $spacing-03;
  }

  p {
    margin-bottom: $spacing-03;
    color: $text-02;
  }
}

.section-body {
  flex: 999 1 30rem;
  min-width: 0;
}

fieldset {
  border: 0;
  padding: 0;
}

.password-row {
  display: flex;
  align-items: center;
  gap: $spacing-05;
}

// keep Save reachable on this long page
.save-bar {
  position: sticky;
  bottom: 0;
  z-index: 1;
  display: flex;
  justify-content: flex-end;
  padding: $spacing-05 $spacing-07;
  background-color: $ui-02;
  border-top: 1px solid $ui-03;
}
</style>
