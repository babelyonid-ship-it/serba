<script>
import { GlButton, GlFormInput, GlSprintf } from '@gitlab/ui';
import { isEqual, uniqueId } from 'lodash-es';
import { s__ } from '~/locale';
import HelpPopover from '~/vue_shared/components/help_popover.vue';
import {
  AGE_MAX_DAYS,
  AGE_MIN_DAYS,
  AGE_PURL_TYPE_LABELS,
  DEFAULT_AGE_DAYS,
  EXCEPT_PACKAGES_FIELD,
} from '../constants';
import { EXCEPTION_KEY_PURL, exceptionsToLines, ruleWithExceptionsForKey } from '../utils';
import FieldRow from '../components/field_row.vue';
import AgeOverrideRow from './age_override_row.vue';
import NameListTextarea from './name_list_textarea.vue';
import {
  buildAgeOverrideRows,
  getAgeDaysError,
  isBlank,
  isGlobalAgeEntry,
  normalizeAgeDays,
  serializeAgeLimits,
} from './age_rule_utils';

const PURL_TYPES = Object.keys(AGE_PURL_TYPE_LABELS);

export default {
  name: 'AgeRuleBuilder',
  EXCEPT_PACKAGES_FIELD,
  AGE_MIN_DAYS,
  AGE_MAX_DAYS,
  components: {
    AgeOverrideRow,
    GlButton,
    GlFormInput,
    GlSprintf,
    FieldRow,
    HelpPopover,
    NameListTextarea,
  },
  props: {
    initRule: {
      type: Object,
      required: true,
    },
    isActive: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['changed'],
  data() {
    return {
      overrideRows: buildAgeOverrideRows(this.initRule.denied),
      lastEmittedDenied: null,
    };
  },
  computed: {
    denied() {
      return this.initRule.denied || [];
    },
    globalIndex() {
      return this.denied.findIndex((entry) => isGlobalAgeEntry(entry));
    },
    globalEntry() {
      return this.denied[this.globalIndex] || null;
    },
    overrides() {
      return this.denied.filter((entry) => !isGlobalAgeEntry(entry));
    },
    unusedPurlTypes() {
      const used = this.overrideRows.flatMap((row) => row.entries.map((entry) => entry.purl_type));
      return PURL_TYPES.filter((purlType) => !used.includes(purlType));
    },
    canAddOverride() {
      return (
        this.unusedPurlTypes.length > 0 && this.overrideRows.every((row) => row.entries.length)
      );
    },
    daysValue() {
      return String(this.globalEntry?.newer_than ?? '');
    },
    daysError() {
      if (this.globalEntry) return getAgeDaysError(this.globalEntry.newer_than);

      // The schema needs at least one limit, but an unticked card isn't part of the policy.
      return this.isActive && !this.overrides.length ? getAgeDaysError(null) : '';
    },
    daysErrorId() {
      return `age-days-error-${this.initRule.id}`;
    },
    showNoGlobalHint() {
      return !this.globalEntry && this.overrides.length > 0;
    },
    exceptionLines() {
      return exceptionsToLines(this.initRule.exceptions || []);
    },
    daysHelp() {
      return {
        content: s__(
          "SecurityOrchestration|Counted from the day the version was published. A newer version is blocked when it's downloaded.",
        ),
      };
    },
  },
  watch: {
    initRule(rule, previousRule) {
      const isRuleReplacement = rule.id !== previousRule.id;
      const hasDeniedChanged = !isEqual(rule.denied, previousRule.denied);
      const isOwnUpdate = isEqual(rule.denied, this.lastEmittedDenied);

      // Rebuild on YAML edits, but preserve row identity and cleared selections on form echoes.
      if (isRuleReplacement || (hasDeniedChanged && !isOwnUpdate)) {
        this.overrideRows = buildAgeOverrideRows(rule.denied);
      }
    },
  },
  methods: {
    updateDays(value) {
      if (isBlank(value)) {
        // An ecosystem-only rule is valid, so clearing the global limit removes it.
        if (this.overrides.length) this.emitDenied(this.overrides);
        return;
      }

      const newerThan = normalizeAgeDays(value);

      let denied;
      if (this.globalEntry) {
        // Update in place so the YAML keeps its entry order.
        denied = [...this.denied];
        denied[this.globalIndex] = { ...this.globalEntry, newer_than: newerThan };
      } else {
        denied = [{ newer_than: newerThan }, ...this.denied];
      }

      this.emitDenied(denied);
    },
    formatGlobalDays(value) {
      if (isBlank(value)) return this.overrides.length ? '' : String(DEFAULT_AGE_DAYS);

      return String(normalizeAgeDays(value));
    },
    handleDaysBlur({ target }) {
      if (this.daysError) this.updateDays(this.formatGlobalDays(target.value));
    },
    handleExceptionsChange(lines) {
      this.$emit('changed', ruleWithExceptionsForKey(this.initRule, lines, EXCEPTION_KEY_PURL));
    },
    emitDenied(denied) {
      this.lastEmittedDenied = denied;
      this.$emit('changed', { ...this.initRule, denied });
    },
    emitOverrideRows() {
      this.emitDenied(serializeAgeLimits({ denied: this.denied, overrideRows: this.overrideRows }));
    },
    updateOverride(updated) {
      this.overrideRows = this.overrideRows.map((row) => (row.id === updated.id ? updated : row));
      this.emitOverrideRows();
    },
    async addOverride() {
      if (!this.canAddOverride) return;

      const row = {
        id: uniqueId('age-override-'),
        newer_than: AGE_MIN_DAYS,
        entries: [{ newer_than: AGE_MIN_DAYS, purl_type: this.unusedPurlTypes[0] }],
      };

      this.overrideRows = [...this.overrideRows, row];
      this.emitOverrideRows();

      await this.$nextTick();

      this.$refs[`override-${row.id}`][0].focusDays();
    },
    async removeOverride(id) {
      this.overrideRows = this.overrideRows.filter((row) => row.id !== id);
      this.emitOverrideRows();

      await this.$nextTick();

      if (this.$refs.addOverride) {
        this.$refs.addOverride.$el.focus();
      } else if (this.overrideRows.length) {
        this.$refs[`override-${this.overrideRows[0].id}`][0].focusEcosystems();
      }
    },
  },
};
</script>

<template>
  <div class="gl-w-full">
    <p class="gl-mb-5 gl-text-subtle" data-testid="age-blurb">
      {{ s__('SecurityOrchestration|Filter out versions you consider too new to trust.') }}
    </p>

    <field-row
      :label="s__('SecurityOrchestration|Filter out versions')"
      label-id="age-limit-label"
      data-testid="age-limit-field"
    >
      <template #label-suffix>
        <help-popover
          icon="information-o"
          class="gl-ml-2"
          trigger-class="!gl-text-subtle"
          :aria-label="s__('SecurityOrchestration|Package age help')"
          :options="daysHelp"
          data-testid="age-days-help"
        />
      </template>
      <div class="gl-flex gl-flex-col gl-gap-5" role="group" aria-labelledby="age-limit-label">
        <div class="gl-flex gl-flex-col gl-gap-3">
          <div class="gl-flex gl-flex-wrap gl-items-center gl-gap-3">
            <gl-sprintf
              :message="
                n__(
                  'SecurityOrchestration|%{ecosystemStart}All ecosystems%{ecosystemEnd} published less than %{daysStart}%{daysEnd} day ago',
                  'SecurityOrchestration|%{ecosystemStart}All ecosystems%{ecosystemEnd} published less than %{daysStart}%{daysEnd} days ago',
                  Number(daysValue) || 0,
                )
              "
            >
              <template #ecosystem="{ content }">
                <span class="gl-w-20 gl-shrink-0">{{ content }}</span>
              </template>
              <template #days>
                <gl-form-input
                  :value="daysValue"
                  width="xs"
                  type="number"
                  :min="$options.AGE_MIN_DAYS"
                  :max="$options.AGE_MAX_DAYS"
                  autocomplete="off"
                  class="gl-w-12 gl-shrink-0 gl-text-center"
                  :formatter="formatGlobalDays"
                  lazy-formatter
                  :aria-label="s__('SecurityOrchestration|Days for all ecosystems')"
                  :state="daysError ? false : null"
                  :aria-describedby="daysError ? daysErrorId : null"
                  data-testid="age-days-input"
                  @input="updateDays"
                  @blur="handleDaysBlur"
                />
              </template>
            </gl-sprintf>
          </div>

          <p
            v-if="daysError"
            :id="daysErrorId"
            class="gl-mb-0 gl-text-sm gl-text-danger"
            data-testid="age-days-error"
          >
            {{ daysError }}
          </p>

          <p
            v-if="showNoGlobalHint"
            class="gl-mb-0 gl-text-subtle"
            data-testid="age-no-global-hint"
          >
            {{ s__('SecurityOrchestration|Ecosystems without their own limit are not checked.') }}
          </p>

          <age-override-row
            v-for="row in overrideRows"
            :key="row.id"
            :ref="`override-${row.id}`"
            :row="row"
            :unused-purl-types="unusedPurlTypes"
            data-testid="age-override-row"
            @changed="updateOverride"
            @remove="removeOverride(row.id)"
          />
        </div>

        <gl-button
          v-if="canAddOverride"
          ref="addOverride"
          icon="plus"
          class="gl-self-start"
          data-testid="age-add-override"
          @click="addOverride"
        >
          {{ s__('SecurityOrchestration|Add a different limit') }}
        </gl-button>
      </div>
    </field-row>

    <field-row
      :label="$options.EXCEPT_PACKAGES_FIELD.label"
      :hint="$options.EXCEPT_PACKAGES_FIELD.hint"
      label-for="age-package-exceptions"
      last
    >
      <!-- A YAML edit gives the rule a new id, so remount to show its exceptions. -->
      <name-list-textarea
        id="age-package-exceptions"
        :key="initRule.id"
        single-line
        :items="exceptionLines"
        :placeholder="$options.EXCEPT_PACKAGES_FIELD.placeholder"
        data-testid="package-exceptions"
        @input="handleExceptionsChange"
      />
    </field-row>
  </div>
</template>
