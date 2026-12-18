<!--
  Copyright (C) 2026 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <cv-grid fullWidth>
    <cv-row>
      <cv-column :md="4" :xlg="10" class="page-title">
        <h2>{{ $t("agents.title") }}</h2>
        <div class="title-description">
          {{ $t("agents.description") }}
        </div>
      </cv-column>
      <cv-column :md="4" :xlg="6">
        <div class="page-toolbar">
          <NsButton
            kind="secondary"
            size="field"
            :icon="Restart20"
            :loading="loading.listAgents"
            :disabled="loading.listAgents"
            @click="refresh"
            class="page-toolbar-item"
            >{{ $t("agents.refresh") }}</NsButton
          >
        </div>
      </cv-column>
    </cv-row>
    <AgentUpdateModal ref="update" />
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
    <cv-row>
      <cv-column>
        <NsTile light>
          <div class="toolbar">
            <NsButton
              :kind="outdatedCount ? 'primary' : 'secondary'"
              :icon="Upgrade20"
              :disabled="!enrollment"
              @click="$refs.update.show(enrollment, outdatedCount)"
              >{{
                outdatedCount
                  ? $tc("agents.update_outdated", outdatedCount, {
                      count: outdatedCount,
                    })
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
                  <div class="mg-bottom-md">
                    {{ $t("agents.no_agents_description") }}
                  </div>
                  <NsButton
                    kind="ghost"
                    :icon="ArrowRight20"
                    @click="goToAppPage(instanceName, 'enrollment')"
                    >{{ $t("agents.go_to_enrollment") }}</NsButton
                  >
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
                    v-if="row.itemtype === 'Computer' && row.items_id"
                    href="#"
                    @click.prevent="
                      openGlpi(`/front/computer.form.php?id=${row.items_id}`)
                    "
                    >{{ row.name }}</cv-link
                  >
                  <template v-else>{{ row.name }}</template>
                  <NsTag
                    v-if="!row.items_id"
                    :label="$t('agents.no_inventory')"
                    kind="warm-gray"
                    size="sm"
                  />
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
                <cv-data-table-cell>
                  {{ formatDateTime(row.last_contact) }}
                  <NsTag
                    v-if="isSilent(row.last_contact)"
                    :label="$t('agents.silent')"
                    kind="warm-gray"
                    size="sm"
                  />
                </cv-data-table-cell>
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
import AgentUpdateModal from "@/components/AgentUpdateModal";
import { isOutdated } from "@/agentVersion";

export default {
  name: "Agents",
  components: { AgentUpdateModal },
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
      agentsPage: [],
      agentColumns: [
        "name",
        "tag",
        "version",
        "remote_addr",
        "last_contact",
        "tasks",
      ],
      loading: {
        getEnrollment: false,
        listAgents: false,
      },
      error: {
        getEnrollment: "",
        listAgents: "",
      },
    };
  },
  computed: {
    ...mapState(["instanceName", "core", "appName"]),
    i18nAgentColumns() {
      return this.agentColumns.map((column) => this.$t("agents.col_" + column));
    },
    outdatedCount() {
      return this.agents.filter((agent) => isOutdated(agent.version)).length;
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
    // same 7 day threshold as the silent agents count of the Status page
    isSilent(epoch) {
      return !epoch || Date.now() / 1000 - epoch > 7 * 24 * 3600;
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
