<script>
import { isEmpty } from 'lodash-es';
import { GlButton, GlFormCharacterCount, GlFormGroup, GlFormInput } from '@gitlab/ui';
import { s__, __, n__, sprintf } from '~/locale';
import HelpPopover from '~/vue_shared/components/help_popover.vue';
import FieldRow from '../components/field_row.vue';
import { isValidReferenceLink } from '../utils';
import {
  PACKAGE_VERSION_ALLOWED,
  PACKAGE_VERSION_DENIED,
  PACKAGE_VERSION_CLI_REASON_LENGTH,
  PACKAGE_VERSION_REASON_MAX_LENGTH,
  PACKAGE_VERSION_LINK_MAX_LENGTH,
} from '../constants';
import NameListTextarea from './name_list_textarea.vue';

const OPTIONAL_ENTRY_KEYS = ['reason', 'reference_link', 'exceptions'];

export default {
  name: 'PackageVersionRuleBuilder',
  components: {
    GlButton,
    GlFormCharacterCount,
    GlFormGroup,
    GlFormInput,
    FieldRow,
    HelpPopover,
    NameListTextarea,
  },
  i18n: {
    optionalText: __('(optional)'),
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
    list: {
      type: String,
      required: false,
      default: PACKAGE_VERSION_DENIED,
      validator: (value) => [PACKAGE_VERSION_DENIED, PACKAGE_VERSION_ALLOWED].includes(value),
    },
  },
  emits: ['changed'],
  reasonMaxLength: PACKAGE_VERSION_REASON_MAX_LENGTH,
  linkMaxLength: PACKAGE_VERSION_LINK_MAX_LENGTH,
  exceptionsPlaceholder: '4.17.21, 4.17.22',
  computed: {
    entries() {
      return this.initRule[this.list] || [];
    },
    isAllowList() {
      return this.list === PACKAGE_VERSION_ALLOWED;
    },
    idPrefix() {
      return this.isAllowList ? 'package-version-allowed' : 'package-version';
    },
    packagesLabelId() {
      return `${this.idPrefix}-packages-label`;
    },
    incompleteRowId() {
      return `${this.idPrefix}-incomplete-row`;
    },
    invalidLinkId() {
      return `${this.idPrefix}-invalid-link`;
    },
    packagesLabel() {
      return this.isAllowList
        ? s__('SecurityOrchestration|Allow these packages')
        : s__('SecurityOrchestration|Deny these packages');
    },
    allowedPackagesHelp() {
      return {
        content: s__(
          'SecurityOrchestration|An allowed version skips the other rules in this policy, in other policies at the same level, and in policies below it. Rules set at a higher level still apply, and a Deny entry in any policy still blocks it.',
        ),
      };
    },
    hasIncompleteRow() {
      return this.entries.some(({ name, version }) => !name || !version);
    },
    showIncompleteRow() {
      return this.isActive && (this.hasIncompleteRow || this.entries.length === 0);
    },
    hasInvalidLink() {
      return this.entries.some((entry) => this.isLinkInvalid(entry));
    },
    showInvalidLink() {
      return this.isActive && this.hasInvalidLink;
    },
    versionHelp() {
      return {
        content: sprintf(
          s__(
            'SecurityOrchestration|An exact version, such as %{exact}, a wildcard, such as %{wildcard}, or a range, such as %{range}.',
          ),
          {
            exact: '4.17.20',
            wildcard: '1.*',
            range: '>=1.0.0 <2.0.0',
          },
        ),
      };
    },
    reasonHelp() {
      if (this.isAllowList) {
        return {
          content: sprintf(
            n__(
              'SecurityOrchestration|Why this version is allowed. Shown in the policy, on the Package rules tab and in the audit event when the version is allowed. Up to %{max} character.',
              'SecurityOrchestration|Why this version is allowed. Shown in the policy, on the Package rules tab and in the audit event when the version is allowed. Up to %{max} characters.',
              PACKAGE_VERSION_REASON_MAX_LENGTH,
            ),
            { max: PACKAGE_VERSION_REASON_MAX_LENGTH },
          ),
        };
      }

      return {
        content: sprintf(
          n__(
            'SecurityOrchestration|Shown to developers when this package is blocked. Up to %{max} character. The CLI shows the first %{cliMax} and the audit event records all of them.',
            'SecurityOrchestration|Shown to developers when this package is blocked. Up to %{max} characters. The CLI shows the first %{cliMax} and the audit event records all of them.',
            PACKAGE_VERSION_REASON_MAX_LENGTH,
          ),
          {
            max: PACKAGE_VERSION_REASON_MAX_LENGTH,
            cliMax: PACKAGE_VERSION_CLI_REASON_LENGTH,
          },
        ),
      };
    },
    exceptionsHelp() {
      return {
        content: this.isAllowList
          ? sprintf(
              s__(
                'SecurityOrchestration|Exact versions this entry does not allow, such as %{version}. The other rules still check them. Separate versions with commas.',
              ),
              { version: '4.17.20' },
            )
          : sprintf(
              s__(
                'SecurityOrchestration|Exact versions this entry does not deny, such as %{version}. The other rules still check them. Separate versions with commas.',
              ),
              { version: '4.17.21' },
            ),
      };
    },
    linkHelp() {
      return {
        content: s__(
          'SecurityOrchestration|Stored with the rule. Must start with http:// or https://.',
        ),
      };
    },
    invalidLinkMessage() {
      return sprintf(
        n__(
          'SecurityOrchestration|Enter a link of up to %{max} character that starts with http:// or https://.',
          'SecurityOrchestration|Enter a link of up to %{max} characters that starts with http:// or https://.',
          PACKAGE_VERSION_LINK_MAX_LENGTH,
        ),
        { max: PACKAGE_VERSION_LINK_MAX_LENGTH },
      );
    },
  },
  methods: {
    emitEntries(entries) {
      this.$emit('changed', { ...this.initRule, [this.list]: entries });
    },
    updateEntry(index, key, value) {
      this.emitEntries(
        this.entries.map((entry, i) => {
          if (i !== index) return entry;

          const updated = { ...entry, [key]: value };
          if (OPTIONAL_ENTRY_KEYS.includes(key) && isEmpty(value)) delete updated[key];
          return updated;
        }),
      );
    },
    addRow() {
      this.emitEntries([...this.entries, { name: '', version: '' }]);
    },
    removeRow(index) {
      this.emitEntries(this.entries.filter((_, i) => i !== index));
    },
    isFieldInvalid(entry, key) {
      return this.isActive && !entry[key];
    },
    isReasonTooLong(entry) {
      return (entry.reason || '').length > PACKAGE_VERSION_REASON_MAX_LENGTH;
    },
    isLinkInvalid(entry) {
      return (
        Boolean(entry.reference_link) &&
        (!isValidReferenceLink(entry.reference_link) ||
          entry.reference_link.length > PACKAGE_VERSION_LINK_MAX_LENGTH)
      );
    },
    fieldId(field, index) {
      return `${this.idPrefix}-${field}-input-${index}`;
    },
    labelTextId(field, index) {
      return `${this.idPrefix}-${field}-label-${index}`;
    },
    countTextId(index) {
      return `${this.idPrefix}-reason-count-${index}`;
    },
    entryAriaLabel(index) {
      return sprintf(s__('SecurityOrchestration|Package (row %{row})'), { row: index + 1 });
    },
    removeAriaLabel({ name, version }) {
      const packageLabel = [name, version].filter(Boolean).join(' ');

      return packageLabel
        ? sprintf(s__('SecurityOrchestration|Remove %{package}'), { package: packageLabel }, false)
        : __('Remove');
    },
    remainingCountText(count) {
      return n__('%d character remaining.', '%d characters remaining.', count);
    },
    overLimitText(count) {
      return n__('%d character over limit.', '%d characters over limit.', count);
    },
  },
};
</script>

<template>
  <div class="gl-w-full">
    <field-row
      :label="packagesLabel"
      :label-id="packagesLabelId"
      last
      :data-testid="`${idPrefix}-packages-field`"
    >
      <template #label-suffix>
        <help-popover
          v-if="isAllowList"
          icon="information-o"
          class="gl-ml-2"
          trigger-class="!gl-text-subtle"
          :aria-label="s__('SecurityOrchestration|Allow packages help')"
          :options="allowedPackagesHelp"
          :data-testid="`${idPrefix}-packages-help`"
        />
      </template>
      <div class="gl-flex gl-flex-col gl-gap-5" role="group" :aria-labelledby="packagesLabelId">
        <div class="gl-flex gl-flex-col gl-gap-5">
          <div
            v-for="(entry, index) in entries"
            :key="index"
            role="group"
            :aria-label="entryAriaLabel(index)"
            class="gl-border-b gl-flex gl-flex-col gl-gap-4 gl-pb-5 last:gl-border-b-0 last:gl-pb-0"
            :data-testid="`${idPrefix}-entry-${index}`"
          >
            <div class="gl-flex gl-flex-wrap gl-items-end gl-gap-3">
              <gl-form-group
                :label="s__('SecurityOrchestration|Package name')"
                :label-for="fieldId('name', index)"
                class="gl-mb-0 gl-w-full @md/panel:gl-w-auto @md/panel:gl-grow"
              >
                <gl-form-input
                  :id="fieldId('name', index)"
                  :value="entry.name"
                  trim
                  :aria-invalid="isFieldInvalid(entry, 'name') ? 'true' : null"
                  :aria-describedby="isFieldInvalid(entry, 'name') ? incompleteRowId : null"
                  :data-testid="`${idPrefix}-name-${index}`"
                  @input="updateEntry(index, 'name', $event)"
                />
              </gl-form-group>
              <gl-form-group
                :label-for="fieldId('version', index)"
                class="gl-mb-0 gl-w-full @md/panel:gl-w-auto @md/panel:gl-grow"
              >
                <template #label>
                  <span :id="labelTextId('version', index)">{{
                    s__('SecurityOrchestration|Package version')
                  }}</span>
                  <help-popover
                    icon="information-o"
                    trigger-class="!gl-text-subtle"
                    :aria-label="s__('SecurityOrchestration|Package version help')"
                    :options="versionHelp"
                    :data-testid="`${idPrefix}-version-help-${index}`"
                  />
                </template>
                <gl-form-input
                  :id="fieldId('version', index)"
                  :value="entry.version"
                  trim
                  :aria-labelledby="labelTextId('version', index)"
                  :aria-invalid="isFieldInvalid(entry, 'version') ? 'true' : null"
                  :aria-describedby="isFieldInvalid(entry, 'version') ? incompleteRowId : null"
                  :data-testid="`${idPrefix}-version-${index}`"
                  @input="updateEntry(index, 'version', $event)"
                />
              </gl-form-group>
              <gl-button
                icon="close"
                :aria-label="removeAriaLabel(entry)"
                :data-testid="`${idPrefix}-remove-package-row`"
                @click="removeRow(index)"
              />
            </div>

            <gl-form-group :label-for="fieldId('exceptions', index)" class="gl-mb-0 gl-w-full">
              <template #label>
                <span :id="labelTextId('exceptions', index)"
                  >{{ s__('SecurityOrchestration|Exceptions') }}
                  <span class="optional-label" :data-testid="`${idPrefix}-optional-label`">{{
                    $options.i18n.optionalText
                  }}</span></span
                >
                <help-popover
                  icon="information-o"
                  trigger-class="!gl-text-subtle"
                  :aria-label="s__('SecurityOrchestration|Exceptions help')"
                  :options="exceptionsHelp"
                  :data-testid="`${idPrefix}-exceptions-help-${index}`"
                />
              </template>
              <name-list-textarea
                :id="fieldId('exceptions', index)"
                single-line
                :items="entry.exceptions"
                :placeholder="$options.exceptionsPlaceholder"
                :aria-labelledby="labelTextId('exceptions', index)"
                :data-testid="`${idPrefix}-exceptions-${index}`"
                @input="updateEntry(index, 'exceptions', $event)"
              />
            </gl-form-group>

            <gl-form-group :label-for="fieldId('reason', index)" class="gl-mb-0 gl-w-full">
              <template #label>
                <span :id="labelTextId('reason', index)"
                  >{{ s__('SecurityOrchestration|Reason') }}
                  <span class="optional-label" :data-testid="`${idPrefix}-optional-label`">{{
                    $options.i18n.optionalText
                  }}</span></span
                >
                <help-popover
                  icon="information-o"
                  trigger-class="!gl-text-subtle"
                  :aria-label="s__('SecurityOrchestration|Reason help')"
                  :options="reasonHelp"
                  :data-testid="`${idPrefix}-reason-help-${index}`"
                />
              </template>
              <gl-form-input
                :id="fieldId('reason', index)"
                :value="entry.reason"
                trim
                :aria-labelledby="labelTextId('reason', index)"
                :maxlength="$options.reasonMaxLength"
                :aria-invalid="isActive && isReasonTooLong(entry) ? 'true' : null"
                :aria-describedby="countTextId(index)"
                :data-testid="`${idPrefix}-reason-${index}`"
                @input="updateEntry(index, 'reason', $event)"
              />
              <gl-form-character-count
                :class="{ 'gl-sr-only': !isReasonTooLong(entry) }"
                :value="entry.reason || ''"
                :limit="$options.reasonMaxLength"
                :count-text-id="countTextId(index)"
              >
                <template #remaining-count-text="{ count }">{{
                  remainingCountText(count)
                }}</template>
                <template #over-limit-text="{ count }">{{ overLimitText(count) }}</template>
              </gl-form-character-count>
            </gl-form-group>

            <gl-form-group :label-for="fieldId('link', index)" class="gl-mb-0 gl-w-full">
              <template #label>
                <span :id="labelTextId('link', index)"
                  >{{ s__('SecurityOrchestration|Reference link') }}
                  <span class="optional-label" :data-testid="`${idPrefix}-optional-label`">{{
                    $options.i18n.optionalText
                  }}</span></span
                >
                <help-popover
                  icon="information-o"
                  trigger-class="!gl-text-subtle"
                  :aria-label="s__('SecurityOrchestration|Reference link help')"
                  :options="linkHelp"
                  :data-testid="`${idPrefix}-link-help-${index}`"
                />
              </template>
              <gl-form-input
                :id="fieldId('link', index)"
                :value="entry.reference_link"
                trim
                :aria-labelledby="labelTextId('link', index)"
                :placeholder="s__('SecurityOrchestration|Starts with http:// or https://')"
                :maxlength="$options.linkMaxLength"
                :aria-invalid="isActive && isLinkInvalid(entry) ? 'true' : null"
                :aria-describedby="isActive && isLinkInvalid(entry) ? invalidLinkId : null"
                :data-testid="`${idPrefix}-link-${index}`"
                @input="updateEntry(index, 'reference_link', $event)"
              />
            </gl-form-group>
          </div>
        </div>

        <gl-button
          icon="plus"
          class="gl-self-start"
          :data-testid="`${idPrefix}-add-package-row`"
          @click="addRow"
        >
          {{ s__('SecurityOrchestration|Add another') }}
        </gl-button>

        <p
          v-if="showIncompleteRow"
          :id="incompleteRowId"
          role="alert"
          class="gl-mb-0 gl-text-danger"
          :data-testid="`${idPrefix}-incomplete-package-row`"
        >
          {{ s__('SecurityOrchestration|Enter a name and version for every package.') }}
        </p>

        <p
          v-if="showInvalidLink"
          :id="invalidLinkId"
          role="alert"
          class="gl-mb-0 gl-text-danger"
          :data-testid="`${idPrefix}-invalid-package-link`"
        >
          {{ invalidLinkMessage }}
        </p>
      </div>
    </field-row>
  </div>
</template>
