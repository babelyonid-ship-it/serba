<script>
import { GlBadge, GlButton, GlCard, GlIcon, GlSkeletonLoader, GlTable } from '@gitlab/ui';
import { s__ } from '~/locale';
import PackageReasonCell from 'ee/security_orchestration/components/policy_drawer/dependency_firewall/package_reason_cell.vue';
import { NAMESPACE_GROUP, PACKAGE_RULE_ALLOW } from '../constants';
import { isDefinedHere, sourcePath } from '../package_rules_utils';

export default {
  name: 'DependencyFirewallPackageRulesTable',
  components: {
    GlBadge,
    GlButton,
    GlCard,
    GlIcon,
    GlSkeletonLoader,
    GlTable,
    PackageReasonCell,
  },
  inject: ['namespaceType'],
  props: {
    items: {
      type: Array,
      required: true,
    },
    loading: {
      type: Boolean,
      required: false,
      default: false,
    },
    canEditPolicies: {
      type: Boolean,
      required: false,
      default: false,
    },
    newPolicyPath: {
      type: String,
      required: false,
      default: '',
    },
  },
  fields: [
    { key: 'name', label: s__('DependencyFirewall|Package'), isRowHeader: true },
    { key: 'version', label: s__('DependencyFirewall|Version') },
    { key: 'rule', label: s__('DependencyFirewall|Rule') },
    { key: 'reason', label: s__('DependencyFirewall|Reason') },
    { key: 'policyName', label: s__('DependencyFirewall|Policy') },
    { key: 'setAt', label: s__('DependencyFirewall|Set at') },
  ],
  computed: {
    isEmpty() {
      return !this.loading && this.items.length === 0;
    },
    definedHereLabel() {
      return this.namespaceType === NAMESPACE_GROUP
        ? s__('SecurityOrchestration|This group')
        : s__('SecurityOrchestration|This project');
    },
    emptyStateDescription() {
      return this.canEditPolicies
        ? s__(
            'DependencyFirewall|Deny or allow package versions for the projects a policy covers. Add entries in a policy; each change is a merge request.',
          )
        : s__(
            'DependencyFirewall|Package rules deny or allow package versions for the projects a policy covers. Only users who can manage security policies can add them.',
          );
    },
  },
  methods: {
    isAllowRule(item) {
      return item.rule === PACKAGE_RULE_ALLOW;
    },
    setAtLabel(item) {
      return isDefinedHere(item) ? this.definedHereLabel : sourcePath(item.source);
    },
  },
};
</script>

<template>
  <section
    v-if="isEmpty"
    class="gl-border gl-flex gl-flex-col gl-items-center gl-gap-4 gl-rounded-lg gl-border-subtle gl-bg-subtle gl-px-5 gl-py-9 gl-text-center"
    data-testid="package-rules-empty-state"
  >
    <gl-icon name="shield" variant="subtle" :size="24" />
    <h2 class="gl-m-0 gl-text-base gl-font-bold gl-leading-20 gl-text-default">
      {{ s__('DependencyFirewall|No package rules yet') }}
    </h2>
    <p class="gl-m-0 gl-max-w-62 gl-leading-20 gl-text-subtle">{{ emptyStateDescription }}</p>
    <gl-button v-if="canEditPolicies" variant="confirm" :href="newPolicyPath">
      {{ s__('DependencyFirewall|New policy') }}
    </gl-button>
  </section>

  <gl-card v-else body-class="gl-p-0">
    <gl-table
      :items="items"
      :fields="$options.fields"
      :busy="loading"
      primary-key="id"
      stacked="md"
      borderless
      class="[&>caption]:gl-sr-only"
      data-testid="dependency-firewall-package-rules-table"
    >
      <template #table-caption>{{ s__('DependencyFirewall|Package rules') }}</template>

      <template #table-busy>
        <gl-skeleton-loader />
      </template>

      <template #cell(name)="{ item }">
        <span class="gl-font-monospace">{{ item.name }}</span>
      </template>

      <template #cell(version)="{ item }">
        <span class="gl-font-monospace">{{ item.version }}</span>
      </template>

      <template #cell(rule)="{ item }">
        <gl-badge v-if="isAllowRule(item)" variant="success">{{
          s__('DependencyFirewall|Allow')
        }}</gl-badge>
        <gl-badge v-else variant="danger">{{ s__('DependencyFirewall|Deny') }}</gl-badge>
      </template>

      <template #cell(reason)="{ item }">
        <package-reason-cell
          :name="item.name"
          :version="item.version"
          :reason="item.reason"
          :reference-link="item.referenceLink"
        />
      </template>

      <template #cell(policyName)="{ item }">
        {{ item.policyName }}
      </template>

      <template #cell(setAt)="{ item }">
        {{ setAtLabel(item) }}
      </template>
    </gl-table>
  </gl-card>
</template>
