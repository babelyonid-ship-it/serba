<script>
import { omit } from 'lodash-es';
import { DEFAULT_FEATURES } from 'ee/security_orchestration/features';
import {
  RULE_TYPE_LICENSE,
  RULE_TYPE_MALICIOUS,
  RULE_TYPE_RISK_SEVERITY,
  RULE_TYPE_PACKAGE_VERSION,
  RULE_TYPE_AGE,
  PACKAGE_VERSION_ALLOWED,
  PACKAGE_VERSION_DENIED,
} from '../constants';
import { buildDefaultRuleForType } from '../utils';
import FixedRuleCard from '../components/fixed_rule_card.vue';

export default {
  name: 'RuleList',
  RULE_TYPE_LICENSE,
  RULE_TYPE_MALICIOUS,
  RULE_TYPE_RISK_SEVERITY,
  RULE_TYPE_PACKAGE_VERSION,
  RULE_TYPE_AGE,
  PACKAGE_VERSION_ALLOWED,
  PACKAGE_VERSION_DENIED,
  components: { FixedRuleCard },
  inject: {
    features: { default: () => DEFAULT_FEATURES },
  },
  props: {
    rules: {
      type: Array,
      required: true,
    },
  },
  emits: ['changed'],
  computed: {
    packageVersionEnabled() {
      return Boolean(this.features.dependency_firewall_package_version);
    },
    ageRuleEnabled() {
      return Boolean(this.features.dependency_firewall_age_rule);
    },
    maliciousRule() {
      return this.findRule(RULE_TYPE_MALICIOUS);
    },
    licenseRule() {
      return this.findRule(RULE_TYPE_LICENSE);
    },
    riskSeverityRule() {
      return this.findRule(RULE_TYPE_RISK_SEVERITY);
    },
    packageVersionRule() {
      return this.findRule(RULE_TYPE_PACKAGE_VERSION);
    },
    ageRule() {
      return this.findRule(RULE_TYPE_AGE);
    },
  },
  methods: {
    findRule(type) {
      return this.rules.find((rule) => rule.type === type) || null;
    },
    toggleRule(type, { checked, draftRule }) {
      if (checked) {
        this.$emit('changed', [...this.rules, draftRule || buildDefaultRuleForType(type)]);
      } else {
        this.$emit(
          'changed',
          this.rules.filter((rule) => rule.type !== type),
        );
      }
    },
    packageVersionRuleWith(list) {
      return this.packageVersionRule?.[list] ? this.packageVersionRule : null;
    },
    togglePackageVersionList(list, { checked, draftRule }) {
      const rule = this.packageVersionRule;

      if (checked) {
        const base = rule || omit(draftRule, [PACKAGE_VERSION_DENIED, PACKAGE_VERSION_ALLOWED]);
        const updated = { ...base, [list]: draftRule[list] };

        if (rule) {
          this.updateRule(RULE_TYPE_PACKAGE_VERSION, updated);
        } else {
          this.$emit('changed', [...this.rules, updated]);
        }
        return;
      }

      const rest = omit(rule, list);
      if (rest[PACKAGE_VERSION_DENIED] || rest[PACKAGE_VERSION_ALLOWED]) {
        this.updateRule(RULE_TYPE_PACKAGE_VERSION, rest);
      } else {
        this.toggleRule(RULE_TYPE_PACKAGE_VERSION, { checked: false });
      }
    },
    updateRule(type, rule) {
      this.$emit(
        'changed',
        this.rules.map((existing) => (existing.type === type ? rule : existing)),
      );
    },
  },
};
</script>

<template>
  <div class="gl-flex gl-flex-col gl-gap-4">
    <fixed-rule-card
      :type="$options.RULE_TYPE_MALICIOUS"
      :label="s__('SecurityOrchestration|Malicious packages')"
      :rule="maliciousRule"
      recommended
      @toggle="toggleRule($options.RULE_TYPE_MALICIOUS, $event)"
      @changed="updateRule($options.RULE_TYPE_MALICIOUS, $event)"
    />

    <fixed-rule-card
      :type="$options.RULE_TYPE_RISK_SEVERITY"
      :label="s__('SecurityOrchestration|Known vulnerabilities')"
      :rule="riskSeverityRule"
      @toggle="toggleRule($options.RULE_TYPE_RISK_SEVERITY, $event)"
      @changed="updateRule($options.RULE_TYPE_RISK_SEVERITY, $event)"
    />

    <fixed-rule-card
      :type="$options.RULE_TYPE_LICENSE"
      :label="s__('SecurityOrchestration|Licenses')"
      :rule="licenseRule"
      @toggle="toggleRule($options.RULE_TYPE_LICENSE, $event)"
      @changed="updateRule($options.RULE_TYPE_LICENSE, $event)"
    />

    <template v-if="packageVersionEnabled">
      <fixed-rule-card
        :type="$options.RULE_TYPE_PACKAGE_VERSION"
        :list="$options.PACKAGE_VERSION_DENIED"
        :label="s__('SecurityOrchestration|Deny packages')"
        :rule="packageVersionRuleWith($options.PACKAGE_VERSION_DENIED)"
        data-testid="deny-packages-card"
        @toggle="togglePackageVersionList($options.PACKAGE_VERSION_DENIED, $event)"
        @changed="updateRule($options.RULE_TYPE_PACKAGE_VERSION, $event)"
      />

      <fixed-rule-card
        :type="$options.RULE_TYPE_PACKAGE_VERSION"
        :list="$options.PACKAGE_VERSION_ALLOWED"
        :label="s__('SecurityOrchestration|Allow packages')"
        :rule="packageVersionRuleWith($options.PACKAGE_VERSION_ALLOWED)"
        data-testid="allow-packages-card"
        @toggle="togglePackageVersionList($options.PACKAGE_VERSION_ALLOWED, $event)"
        @changed="updateRule($options.RULE_TYPE_PACKAGE_VERSION, $event)"
      />
    </template>

    <fixed-rule-card
      v-if="ageRuleEnabled"
      :type="$options.RULE_TYPE_AGE"
      :label="s__('SecurityOrchestration|Package age')"
      :rule="ageRule"
      data-testid="age-card"
      @toggle="toggleRule($options.RULE_TYPE_AGE, $event)"
      @changed="updateRule($options.RULE_TYPE_AGE, $event)"
    />
  </div>
</template>
