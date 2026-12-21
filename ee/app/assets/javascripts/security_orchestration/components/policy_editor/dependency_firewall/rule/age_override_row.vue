<script>
import { GlButton, GlCollapsibleListbox, GlFormInput, GlSprintf } from '@gitlab/ui';
import { s__, n__, sprintf } from '~/locale';
import { renderMultiSelectText } from '../../utils';
import { AGE_MAX_DAYS, AGE_MIN_DAYS, AGE_PURL_TYPE_LABELS } from '../constants';
import {
  getAgeDaysError,
  isBlank,
  normalizeAgeDays,
  updateAgeRowDays,
  updateAgeRowEcosystems,
} from './age_rule_utils';

const PURL_TYPES = Object.keys(AGE_PURL_TYPE_LABELS);

export default {
  name: 'AgeOverrideRow',
  AGE_MIN_DAYS,
  AGE_MAX_DAYS,
  components: { GlButton, GlCollapsibleListbox, GlFormInput, GlSprintf },
  props: {
    row: {
      type: Object,
      required: true,
    },
    unusedPurlTypes: {
      type: Array,
      required: true,
    },
  },
  emits: ['changed', 'remove'],
  expose: ['focusDays', 'focusEcosystems'],
  computed: {
    selectedEcosystems() {
      return this.row.entries.map((entry) => entry.purl_type);
    },
    daysValue() {
      return String(this.row.newer_than ?? '');
    },
    daysError() {
      return getAgeDaysError(this.row.newer_than);
    },
    daysErrorId() {
      return `age-override-days-error-${this.row.id}`;
    },
    ecosystemToggleId() {
      return `age-override-ecosystem-${this.row.id}`;
    },
    ecosystemLabelId() {
      return `age-override-ecosystem-label-${this.row.id}`;
    },
    ecosystemText() {
      return this.selectedEcosystems.map((purlType) => this.ecosystemLabel(purlType)).join(', ');
    },
    ecosystemItems() {
      const values = PURL_TYPES.filter(
        (value) => this.selectedEcosystems.includes(value) || this.unusedPurlTypes.includes(value),
      );
      const unknown = this.selectedEcosystems.filter((purlType) => !PURL_TYPES.includes(purlType));

      return [...values, ...unknown].map((value) => ({ value, text: this.ecosystemLabel(value) }));
    },
    ecosystemToggleText() {
      if (!this.row.entries.length) return s__('SecurityOrchestration|Select ecosystems');

      return renderMultiSelectText({
        selected: this.selectedEcosystems,
        items: Object.fromEntries(this.ecosystemItems.map(({ value, text }) => [value, text])),
        useAllSelected: false,
      });
    },
    message() {
      return n__(
        'SecurityOrchestration|%{ecosystemStart}%{ecosystemEnd} published less than %{daysStart}%{daysEnd} day ago',
        'SecurityOrchestration|%{ecosystemStart}%{ecosystemEnd} published less than %{daysStart}%{daysEnd} days ago',
        Number(this.row.newer_than) || 0,
      );
    },
    daysLabel() {
      if (!this.row.entries.length) {
        return s__('SecurityOrchestration|Days for selected ecosystems');
      }

      return sprintf(
        s__('SecurityOrchestration|Days for %{ecosystem}'),
        { ecosystem: this.ecosystemText },
        false,
      );
    },
    removeLabel() {
      if (!this.row.entries.length) return s__('SecurityOrchestration|Remove ecosystem limit');

      return sprintf(
        s__('SecurityOrchestration|Remove %{ecosystem}'),
        { ecosystem: this.ecosystemText },
        false,
      );
    },
  },
  methods: {
    ecosystemLabel(purlType) {
      return AGE_PURL_TYPE_LABELS[purlType] || purlType;
    },
    formatDays(value) {
      return String(normalizeAgeDays(value));
    },
    updateDays(value) {
      if (isBlank(value)) return;

      this.$emit('changed', updateAgeRowDays(this.row, normalizeAgeDays(value)));
    },
    handleDaysBlur({ target }) {
      if (this.daysError) this.updateDays(this.formatDays(target.value));
    },
    updateEcosystems(purlTypes) {
      this.$emit('changed', updateAgeRowEcosystems(this.row, purlTypes));
    },
    async clearEcosystems() {
      this.updateEcosystems([]);
      await this.$nextTick();
      this.focusEcosystems();
    },
    focusDays() {
      this.$refs.days.focus();
      this.$refs.days.select();
    },
    focusEcosystems() {
      this.$refs.ecosystems.$el.querySelector('[role="combobox"]')?.focus();
    },
  },
};
</script>

<template>
  <div>
    <div class="gl-flex gl-items-start gl-gap-3">
      <!-- Fits "days ago", so the remove button stays put when the count changes. -->
      <div class="gl-flex gl-min-w-0 gl-flex-wrap gl-items-center gl-gap-3 @md/panel:gl-min-w-62">
        <gl-sprintf :message="message">
          <template #ecosystem>
            <span :id="ecosystemLabelId" class="gl-sr-only">{{
              s__('SecurityOrchestration|Ecosystem')
            }}</span>
            <gl-collapsible-listbox
              ref="ecosystems"
              multiple
              block
              class="gl-w-20 gl-shrink-0"
              :toggle-id="ecosystemToggleId"
              :toggle-aria-labelled-by="ecosystemLabelId"
              :header-text="s__('SecurityOrchestration|Ecosystem')"
              :reset-button-label="__('Clear all')"
              :items="ecosystemItems"
              :selected="selectedEcosystems"
              :toggle-text="ecosystemToggleText"
              data-testid="age-override-ecosystem"
              @select="updateEcosystems"
              @reset="clearEcosystems"
            />
          </template>
          <template #days>
            <gl-form-input
              :id="`age-override-days-${row.id}`"
              ref="days"
              :value="daysValue"
              width="xs"
              type="number"
              :min="$options.AGE_MIN_DAYS"
              :max="$options.AGE_MAX_DAYS"
              autocomplete="off"
              class="gl-w-12 gl-shrink-0 gl-text-center"
              :formatter="formatDays"
              lazy-formatter
              :aria-label="daysLabel"
              :state="daysError ? false : null"
              :aria-describedby="daysError ? daysErrorId : null"
              data-testid="age-override-days"
              @input="updateDays"
              @blur="handleDaysBlur"
            />
          </template>
        </gl-sprintf>
      </div>
      <gl-button
        class="gl-shrink-0"
        icon="close"
        :aria-label="removeLabel"
        data-testid="age-override-remove"
        @click="$emit('remove')"
      />
    </div>
    <p
      v-if="daysError"
      :id="daysErrorId"
      class="gl-mb-0 gl-mt-2 gl-text-sm gl-text-danger"
      data-testid="age-override-days-error"
    >
      {{ daysError }}
    </p>
  </div>
</template>
