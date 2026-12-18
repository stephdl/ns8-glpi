<!--
  Copyright (C) 2026 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <cv-grid fullWidth>
    <cv-row>
      <cv-column class="page-title">
        <h2>{{ $t("agents.title") }}</h2>
      </cv-column>
    </cv-row>
    <AgentEnrollmentModal ref="enrollment" />
    <AgentUpdateModal ref="update" />
    <cv-row v-if="error.removeKey">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.remove-enrollment-key')"
          :description="error.removeKey"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="error.getEnrollment">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.get-enrollment')"
          :description="error.getEnrollment"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="enrollment && inventoryNotice">
      <cv-column>
        <NsInlineNotification
          :kind="inventoryNotice.kind"
          :title="$t(inventoryNotice.title)"
          :description="$t(inventoryNotice.description)"
          :actionLabel="$t('agents.go_to_settings')"
          @action="goToAppPage(instanceName, 'settings')"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="enrollment && enrollment.deploy_plugin.active">
      <cv-column>
        <NsInlineNotification
          kind="info"
          :title="$t('agents.deploy_active_title')"
          :description="
            $t('agents.deploy_active_description', {
              version: enrollment.deploy_plugin.version,
            })
          "
          :actionLabel="$t('agents.open_packages')"
          @action="openGlpi('/plugins/glpiinventory/front/deploypackage.php')"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <NsTile light>
          <h4 class="mg-bottom-md">{{ $t("agents.enrollment") }}</h4>
          <cv-skeleton-text
            v-if="loading.getEnrollment && !enrollment"
            :paragraph="true"
            :line-count="3"
          />
          <template v-else-if="enrollment && usesKeys">
            <p class="mg-bottom-md">{{ $t("agents.keys_description") }}</p>
            <div class="toolbar">
              <NsButton kind="primary" :icon="Add20" @click="showAddKeyModal">{{
                $t("agents.add_key")
              }}</NsButton>
            </div>
            <NsDataTable
              :allRows="enrollment.keys"
              :columns="i18nKeyColumns"
              :rawColumns="keyColumns"
              :sortable="true"
              :pageSizes="[10, 25, 50]"
              :overflow-menu="true"
              :isLoading="loading.getEnrollment"
              :skeletonRows="2"
              :itemsPerPageLabel="core.$t('pagination.items_per_page')"
              :rangeOfTotalItemsLabel="
                core.$t('pagination.range_of_total_items')
              "
              :ofTotalPagesLabel="core.$t('pagination.of_total_pages')"
              :backwardText="core.$t('pagination.previous_page')"
              :forwardText="core.$t('pagination.next_page')"
              :pageNumberLabel="core.$t('pagination.page_number')"
              @updatePage="keysPage = $event"
            >
              <template slot="empty-state">
                <NsEmptyState :title="$t('agents.no_keys')">
                  <template #description>
                    <div class="mg-bottom-md">
                      {{ $t("agents.no_keys_description") }}
                    </div>
                    <NsButton
                      kind="primary"
                      :icon="Add20"
                      @click="showAddKeyModal"
                      >{{ $t("agents.add_key") }}</NsButton
                    >
                  </template>
                </NsEmptyState>
              </template>
              <template slot="data">
                <cv-data-table-row
                  v-for="(row, rowIndex) in keysPage"
                  :key="`${rowIndex}`"
                  :value="`${rowIndex}`"
                >
                  <cv-data-table-cell>
                    <cv-link href="#" @click.prevent="showCommands(row)">{{
                      row.name
                    }}</cv-link>
                  </cv-data-table-cell>
                  <cv-data-table-cell>{{
                    agentsByTag[row.name] || 0
                  }}</cv-data-table-cell>
                  <cv-data-table-cell>{{
                    formatDateTime(row.date_creation)
                  }}</cv-data-table-cell>
                  <cv-data-table-cell class="table-overflow-menu-cell">
                    <cv-overflow-menu flip-menu class="table-overflow-menu">
                      <cv-overflow-menu-item @click="showCommands(row)">
                        <NsMenuItem
                          :icon="Launch20"
                          :label="$t('agents.show_commands')"
                        />
                      </cv-overflow-menu-item>
                      <NsMenuDivider />
                      <cv-overflow-menu-item
                        danger
                        @click="showRemoveKeyModal(row)"
                      >
                        <NsMenuItem
                          :icon="TrashCan20"
                          :label="$t('agents.remove_key')"
                        />
                      </cv-overflow-menu-item>
                    </cv-overflow-menu>
                  </cv-data-table-cell>
                </cv-data-table-row>
              </template>
            </NsDataTable>
          </template>
          <template v-else-if="enrollment">
            <p class="mg-bottom-md">
              {{
                enrollment.auth_required === "basic_auth"
                  ? $t("agents.shared_login_description")
                  : $t("agents.no_auth_description")
              }}
            </p>
            <NsButton
              kind="primary"
              :icon="Launch20"
              :disabled="!enrollment.inventory_enabled"
              @click="showCommands(null)"
              >{{ $t("agents.show_commands") }}</NsButton
            >
          </template>
        </NsTile>
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <NsTile light>
          <h4 class="mg-bottom-md">{{ $t("agents.agents") }}</h4>
          <div class="toolbar">
            <NsButton
              kind="secondary"
              :icon="Restart20"
              :loading="loading.listAgents"
              :disabled="loading.listAgents"
              @click="refresh"
              >{{ $t("agents.refresh") }}</NsButton
            >
            <NsButton
              kind="tertiary"
              :icon="Upgrade20"
              :disabled="!enrollment"
              @click="$refs.update.show(enrollment, outdatedCount)"
              >{{
                outdatedCount
                  ? $t("agents.update_agents_count", { count: outdatedCount })
                  : $t("agents.update_agents")
              }}</NsButton
            >
          </div>
          <NsDataTable
            :allRows="agents"
            :columns="i18nAgentColumns"
            :rawColumns="agentColumns"
            :sortable="true"
            :pageSizes="[10, 25, 50, 100]"
            isSearchable
            :searchPlaceholder="$t('agents.search_agents')"
            :searchClearLabel="core.$t('common.clear_search')"
            :noSearchResultsLabel="core.$t('common.no_search_results')"
            :noSearchResultsDescription="
              core.$t('common.no_search_results_description')
            "
            :isLoading="loading.listAgents"
            :skeletonRows="3"
            :isErrorShown="!!error.listAgents"
            :errorTitle="$t('action.list-agents')"
            :errorDescription="error.listAgents"
            :itemsPerPageLabel="core.$t('pagination.items_per_page')"
            :rangeOfTotalItemsLabel="core.$t('pagination.range_of_total_items')"
            :ofTotalPagesLabel="core.$t('pagination.of_total_pages')"
            :backwardText="core.$t('pagination.previous_page')"
            :forwardText="core.$t('pagination.next_page')"
            :pageNumberLabel="core.$t('pagination.page_number')"
            @updatePage="agentsPage = $event"
          >
            <template slot="empty-state">
              <NsEmptyState :title="$t('agents.no_agents')">
                <template #description>
                  {{ $t("agents.no_agents_description") }}
                </template>
              </NsEmptyState>
            </template>
            <template slot="data">
              <cv-data-table-row
                v-for="(row, rowIndex) in agentsPage"
                :key="`${rowIndex}`"
                :value="`${rowIndex}`"
              >
                <cv-data-table-cell class="break-word">
                  <cv-link
                    v-if="row.itemtype === 'Computer'"
                    href="#"
                    @click.prevent="
                      openGlpi(`/front/computer.form.php?id=${row.items_id}`)
                    "
                    >{{ row.name }}</cv-link
                  >
                  <template v-else>{{ row.name }}</template>
                </cv-data-table-cell>
                <cv-data-table-cell>{{ row.tag || "-" }}</cv-data-table-cell>
                <cv-data-table-cell>
                  {{ row.version || "-" }}
                  <NsTag
                    v-if="isOutdated(row.version)"
                    :label="$t('agents.outdated')"
                    kind="warm-gray"
                    size="sm"
                  />
                </cv-data-table-cell>
                <cv-data-table-cell>{{
                  row.remote_addr || "-"
                }}</cv-data-table-cell>
                <cv-data-table-cell>{{
                  formatDateTime(row.last_contact)
                }}</cv-data-table-cell>
                <cv-data-table-cell>
                  <NsTag
                    v-if="row.deploy"
                    :label="$t('agents.task_deploy')"
                    kind="blue"
                    size="sm"
                  />
                  <NsTag
                    v-if="row.collect"
                    :label="$t('agents.task_collect')"
                    kind="teal"
                    size="sm"
                  />
                  <template v-if="!row.deploy && !row.collect">-</template>
                </cv-data-table-cell>
              </cv-data-table-row>
            </template>
          </NsDataTable>
        </NsTile>
      </cv-column>
    </cv-row>
    <NsModal
      size="default"
      :visible="isShownAddKeyModal"
      :primary-button-disabled="loading.addKey"
      :isLoading="loading.addKey"
      @modal-hidden="isShownAddKeyModal = false"
      @primary-click="addKey"
    >
      <template slot="title">{{ $t("agents.add_key") }}</template>
      <template slot="content">
        <p class="mg-bottom-md">{{ $t("agents.add_key_description") }}</p>
        <cv-form @submit.prevent="addKey">
          <NsTextInput
            v-model.trim="newKeyName"
            :label="$t('agents.key_name')"
            :helper-text="$t('agents.key_name_helper')"
            :invalid-message="$t(error.name)"
            :disabled="loading.addKey"
            ref="name"
          />
        </cv-form>
        <NsInlineNotification
          v-if="error.addKey"
          kind="error"
          :title="$t('action.add-enrollment-key')"
          :description="error.addKey"
          :showCloseButton="false"
        />
      </template>
      <template slot="secondary-button">{{
        core.$t("common.cancel")
      }}</template>
      <template slot="primary-button">{{ $t("agents.add_key") }}</template>
    </NsModal>
    <NsDangerDeleteModal
      :isShown="!!keyToRemove"
      :name="keyToRemove ? keyToRemove.name : ''"
      :title="$t('agents.remove_key')"
      :warning="$t('agents.remove_key_warning')"
      :description="
        $t('agents.remove_key_description', {
          name: keyToRemove ? keyToRemove.name : '',
        })
      "
      :typeToConfirm="
        $t('agents.remove_key_type_to_confirm', {
          name: keyToRemove ? keyToRemove.name : '',
        })
      "
      :deleteLabel="$t('agents.remove_key')"
      :cancelLabel="core.$t('common.cancel')"
      :loading="loading.removeKey"
      @hide="keyToRemove = null"
      @confirmDelete="removeKey"
    />
  </cv-grid>
</template>

<script>
import { mapState } from "vuex";
import {
  QueryParamService,
  UtilService,
  TaskService,
  IconService,
  PageTitleService,
} from "@nethserver/ns8-ui-lib";
import ModuleTask from "@/mixins/moduleTask";
import AgentEnrollmentModal from "@/components/AgentEnrollmentModal";
import AgentUpdateModal from "@/components/AgentUpdateModal";
import { isOutdated } from "@/agentVersion";

export default {
  name: "Agents",
  components: { AgentEnrollmentModal, AgentUpdateModal },
  mixins: [
    TaskService,
    IconService,
    UtilService,
    QueryParamService,
    PageTitleService,
    ModuleTask,
  ],
  pageTitle() {
    return this.$t("agents.title") + " - " + this.appName;
  },
  data() {
    return {
      q: {
        page: "agents",
      },
      urlCheckInterval: null,
      enrollment: null,
      agents: [],
      keysPage: [],
      agentsPage: [],
      keyColumns: ["name", "agents", "date_creation"],
      agentColumns: [
        "name",
        "tag",
        "version",
        "remote_addr",
        "last_contact",
        "tasks",
      ],
      isShownAddKeyModal: false,
      newKeyName: "",
      keyToRemove: null,
      loading: {
        getEnrollment: false,
        listAgents: false,
        addKey: false,
        removeKey: false,
      },
      error: {
        getEnrollment: "",
        listAgents: "",
        addKey: "",
        removeKey: "",
        name: "",
      },
    };
  },
  computed: {
    ...mapState(["instanceName", "core", "appName"]),
    i18nKeyColumns() {
      return this.keyColumns.map((column) =>
        this.$t("agents.key_col_" + column)
      );
    },
    i18nAgentColumns() {
      return this.agentColumns.map((column) => this.$t("agents.col_" + column));
    },
    outdatedCount() {
      return this.agents.filter((agent) => isOutdated(agent.version)).length;
    },
    usesKeys() {
      return this.enrollment.auth_required === "client_credentials";
    },
    // Keys and agents are linked only by the tag the commands propose by default
    agentsByTag() {
      const counts = {};
      for (const agent of this.agents) {
        counts[agent.tag] = (counts[agent.tag] || 0) + 1;
      }
      return counts;
    },
    inventoryNotice() {
      const e = this.enrollment;
      if (!e.inventory_enabled) {
        return {
          kind: "warning",
          title: "agents.inventory_disabled_title",
          description: "agents.inventory_disabled_description",
        };
      }
      if (e.auth_required === "none") {
        return {
          kind: "warning",
          title: "agents.no_auth_title",
          description: "agents.no_auth_warning",
        };
      }
      if (!["client_credentials", "basic_auth"].includes(e.auth_required)) {
        return {
          kind: "error",
          title: "agents.auth_unset_title",
          description: "agents.auth_unset_description",
        };
      }
      return null;
    },
  },
  created() {
    this.refresh();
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
    isOutdated,
    refresh() {
      this.getEnrollment();
      this.listAgents();
    },
    openGlpi(path) {
      const base = this.enrollment.server_url.replace(/\/$/, "");
      window.open(base + path, "_blank", "noopener");
    },
    formatDateTime(epoch) {
      return epoch ? new Date(epoch * 1000).toLocaleString() : "-";
    },
    getEnrollment() {
      this.loading.getEnrollment = true;
      this.error.getEnrollment = "";
      const fail = (message) => {
        this.error.getEnrollment = message;
        this.loading.getEnrollment = false;
      };
      this.runModuleTask({
        action: "get-enrollment",
        completed: (output) => {
          this.enrollment = output;
          this.loading.getEnrollment = false;
        },
        aborted: fail,
        failed: fail,
      });
    },
    listAgents() {
      this.loading.listAgents = true;
      this.error.listAgents = "";
      const fail = (message) => {
        this.error.listAgents = message;
        this.loading.listAgents = false;
      };
      this.runModuleTask({
        action: "list-agents",
        completed: (output) => {
          this.agents = output.agents;
          this.loading.listAgents = false;
        },
        aborted: fail,
        failed: fail,
      });
    },
    showCommands(key, secret = null) {
      this.$refs.enrollment.show(this.enrollment, key, secret);
    },
    showAddKeyModal() {
      this.newKeyName = "";
      this.error.addKey = "";
      this.error.name = "";
      this.isShownAddKeyModal = true;
      this.$nextTick(() => this.focusElement("name"));
    },
    addKey() {
      this.error.addKey = "";
      this.error.name = "";
      if (!/^[A-Za-z0-9][A-Za-z0-9_.-]{0,62}$/.test(this.newKeyName)) {
        this.error.name = "agents.key_name_invalid";
        this.focusElement("name");
        return;
      }
      this.loading.addKey = true;
      const fail = (message) => {
        this.error.addKey = message;
        this.loading.addKey = false;
      };
      this.runModuleTask({
        action: "add-enrollment-key",
        data: { name: this.newKeyName },
        completed: (key) => {
          this.loading.addKey = false;
          this.isShownAddKeyModal = false;
          // The list keeps no secret, like the one get-enrollment returns
          // eslint-disable-next-line no-unused-vars
          const { client_secret, ...listed } = key;
          this.enrollment.keys.push(listed);
          // The only time the secret shows without a regeneration
          this.showCommands(listed, key);
        },
        validationFailed: (errors) => {
          this.loading.addKey = false;
          this.error.name = "agents." + errors[0].error;
          this.focusElement("name");
        },
        aborted: fail,
        failed: fail,
      });
    },
    showRemoveKeyModal(key) {
      this.keyToRemove = key;
    },
    removeKey() {
      this.loading.removeKey = true;
      this.error.removeKey = "";
      const fail = (message) => {
        this.error.removeKey = message;
        this.loading.removeKey = false;
        this.keyToRemove = null;
      };
      this.runModuleTask({
        action: "remove-enrollment-key",
        data: { id: this.keyToRemove.id },
        title: this.$t("agents.remove_key_task", {
          name: this.keyToRemove.name,
        }),
        isNotificationHidden: false,
        completed: () => {
          this.loading.removeKey = false;
          this.keyToRemove = null;
          this.getEnrollment();
        },
        aborted: fail,
        failed: fail,
      });
    },
  },
};
</script>

<style scoped lang="scss">
@import "../styles/carbon-utils";

.mg-bottom-md {
  margin-bottom: $spacing-05;
}

.toolbar {
  margin-bottom: $spacing-05;
}

.break-word {
  overflow-wrap: anywhere;
}

// The two task tags sit side by side in one cell
.bx--tag + .bx--tag {
  margin-left: $spacing-02;
}
</style>
