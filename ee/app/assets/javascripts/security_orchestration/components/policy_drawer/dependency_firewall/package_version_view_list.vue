<script>
import { s__ } from '~/locale';
import AccordionTableList from '../scan_result/accordion_table_list.vue';
import PackageReasonCell from './package_reason_cell.vue';

export default {
  name: 'PackageVersionViewList',
  components: { AccordionTableList, PackageReasonCell },
  props: {
    isDenied: { type: Boolean, required: false, default: false },
    items: { type: Array, required: false, default: () => [] },
  },
  fields: [
    { key: 'name', label: s__('SecurityOrchestration|Package name'), isRowHeader: true },
    { key: 'version', label: s__('SecurityOrchestration|Package version') },
    { key: 'reason', label: s__('SecurityOrchestration|Reason') },
  ],
  computed: {
    title() {
      return this.isDenied
        ? s__('SecurityOrchestration|Denied package versions')
        : s__('SecurityOrchestration|Allowed package versions');
    },
    description() {
      return this.isDenied
        ? s__(
            'SecurityOrchestration|A denied version is blocked, or allowed with a warning when the enforcement type is Advisory.',
          )
        : s__(
            'SecurityOrchestration|An allowed version skips the other rules in this policy, in other policies at the same level, and in policies below it. Rules set at a higher level still apply, and a Deny entry in any policy still applies. An allow in an Advisory policy never lifts a block from an Enforced policy.',
          );
    },
  },
};
</script>

<template>
  <accordion-table-list
    :title="title"
    :description="description"
    :fields="$options.fields"
    :items="items"
  >
    <template #cell(name)="{ item }">
      <span class="gl-font-monospace gl-wrap-anywhere">{{ item.name }}</span>
    </template>
    <template #cell(version)="{ item }">
      <span class="gl-font-monospace gl-wrap-anywhere">{{ item.version }}</span>
    </template>
    <template #cell(reason)="{ item }">
      <package-reason-cell
        :name="item.name"
        :version="item.version"
        :reason="item.reason"
        :reference-link="item.referenceLink"
      />
    </template>
  </accordion-table-list>
</template>
