<script>
import { GlBadge, GlDisclosureDropdown, GlKeysetPagination, GlTableLite } from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { __, formatNumber, n__, s__, sprintf } from '~/locale';
import ClipboardButton from '~/vue_shared/components/clipboard_button.vue';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import { CELL_CLASS, SIGNING_KEY_ALGORITHM_LABELS } from '../../constants';
import { ACTIONS_FIELD } from '../../formats/shared';

const rowActionsRef = (index) => `rowActions${index}`;

export default {
  name: 'ArtifactRegistrySigningKeysCard',
  components: {
    ClipboardButton,
    CrudComponent,
    GlBadge,
    GlDisclosureDropdown,
    GlKeysetPagination,
    GlTableLite,
  },
  props: {
    title: {
      type: String,
      required: true,
    },
    caption: {
      type: String,
      required: true,
    },
    emptyText: {
      type: String,
      required: true,
    },
    addText: {
      type: String,
      required: true,
    },
    signingKeys: {
      type: Object,
      required: false,
      default: null,
    },
    isLoading: {
      type: Boolean,
      required: false,
      default: false,
    },
    paginationDisabled: {
      type: Boolean,
      required: false,
      default: false,
    },
    canAdd: {
      type: Boolean,
      required: false,
      default: false,
    },
    canDelete: {
      type: Boolean,
      required: false,
      default: false,
    },
    startWithForm: {
      type: Boolean,
      required: false,
      default: false,
    },
    settingDefault: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['prev', 'next', 'set-default', 'delete-key'],
  data() {
    return {
      rowToggleIdPrefix: uniqueId('signing-key-actions-'),
    };
  },
  computed: {
    keys() {
      return this.signingKeys?.nodes ?? [];
    },
    pageInfo() {
      return this.signingKeys?.pageInfo ?? {};
    },
    hasPages() {
      return Boolean(this.pageInfo.hasNextPage || this.pageInfo.hasPreviousPage);
    },
    isOnlyKey() {
      return this.keys.length === 1 && !this.hasPages;
    },
    rowActions() {
      return this.keys.map((key, index) => this.actionsFor(key, index));
    },
  },
  mounted() {
    if (this.canAdd && this.startWithForm) this.$refs.crud.showForm();
  },
  methods: {
    algorithmLabel(algorithm) {
      return SIGNING_KEY_ALGORITHM_LABELS[algorithm] ?? algorithm;
    },
    // The card hides Add key while its form is open, so callers learn whether it was there.
    focusAddButton() {
      const addButton = this.$el.querySelector('[data-testid="crud-form-toggle"]');
      addButton?.focus();
      return Boolean(addButton);
    },
    copyTitle(name) {
      return sprintf(s__('ArtifactRegistry|Copy fingerprint of %{name}'), { name });
    },
    rowActionsLabel({ name }) {
      return sprintf(s__('ArtifactRegistry|More actions for %{name}'), { name }, false);
    },
    rowToggleId(index) {
      return `${this.rowToggleIdPrefix}-${index}`;
    },
    actionsFor(key, index) {
      const actions = [];

      if (this.canAdd && !key.default) {
        const setDefault = { text: s__('ArtifactRegistry|Set as default') };

        // A disabled item still runs its action on click, so it gets none.
        actions.push(
          this.settingDefault
            ? { ...setDefault, disabled: true }
            : { ...setDefault, action: () => this.$emit('set-default', key) },
        );
      }

      const isInUse = key.repositoriesCount > 0;

      // The backend refuses to delete a key in use, or the default key while other keys exist.
      if (this.canDelete && !isInUse && (!key.default || this.isOnlyKey)) {
        actions.push({
          text: __('Delete'),
          variant: 'danger',
          action: () =>
            this.$emit('delete-key', { key, index, trigger: `#${this.rowToggleId(index)}` }),
        });
      }

      return actions;
    },
    usedByText(count) {
      return sprintf(
        n__(
          'ArtifactRegistry|Used by %{count} repository',
          'ArtifactRegistry|Used by %{count} repositories',
          count,
        ),
        { count: formatNumber(count) },
      );
    },
    // eslint-disable-next-line vue/no-unused-properties -- called by the panel via $refs
    focusAfterDelete(index) {
      const rowActions = this.$refs[rowActionsRef(Math.min(index, this.keys.length - 1))];

      if (rowActions) {
        rowActions.focusToggle();
        return true;
      }

      return this.focusAddButton();
    },
    rowActionsRef,
    copyPublicKeyTitle(name) {
      return sprintf(s__('ArtifactRegistry|Copy public key of %{name}'), { name });
    },
  },
  fields: [
    { key: 'name', label: s__('ArtifactRegistry|Name'), tdClass: CELL_CLASS, isRowHeader: true },
    { key: 'fingerprint', label: s__('ArtifactRegistry|Fingerprint'), tdClass: CELL_CLASS },
    { key: 'algorithm', label: s__('ArtifactRegistry|Algorithm'), tdClass: CELL_CLASS },
    { ...ACTIONS_FIELD, thClass: 'gl-text-right' },
  ],
};
</script>

<template>
  <crud-component
    ref="crud"
    :title="title"
    title-tag="h3"
    :is-loading="isLoading"
    body-class="!gl-m-0"
    data-testid="signing-keys-card"
    :toggle-text="canAdd ? addText : null"
    @hide-form="$nextTick(focusAddButton)"
  >
    <template v-if="canAdd" #form="{ hideForm }">
      <slot name="form" :hide-form="hideForm" />
    </template>

    <template v-if="!keys.length" #empty>{{ emptyText }}</template>

    <gl-table-lite
      :fields="$options.fields"
      :items="keys"
      stacked="sm"
      class="gl-mb-0 [&>caption]:gl-sr-only"
    >
      <template #table-caption>{{ caption }}</template>

      <template #cell(name)="{ item }">
        <div
          class="gl-flex gl-flex-wrap gl-items-center gl-justify-end gl-gap-2 @sm:gl-justify-start"
        >
          <span class="gl-wrap-anywhere" data-testid="signing-key-name">{{ item.name }}</span>
          <gl-badge v-if="item.default" data-testid="signing-key-default-badge">
            {{ s__('ArtifactRegistry|Default') }}
          </gl-badge>
        </div>
        <span
          v-if="item.repositoriesCount > 0"
          class="gl-block gl-text-sm gl-text-subtle"
          data-testid="signing-key-used-by"
        >
          {{ usedByText(item.repositoriesCount) }}
        </span>
      </template>

      <template #cell(fingerprint)="{ item }">
        <div class="gl-flex gl-items-center gl-gap-2">
          <span class="gl-break-all gl-font-monospace" data-testid="signing-key-fingerprint">{{
            item.fingerprint
          }}</span>
          <clipboard-button
            :text="item.fingerprint"
            :title="copyTitle(item.name)"
            category="tertiary"
            size="small"
            class="gl-shrink-0"
            data-testid="signing-key-copy-fingerprint"
          />
        </div>
      </template>

      <template #cell(algorithm)="{ item }">
        <span data-testid="signing-key-algorithm">{{ algorithmLabel(item.algorithm) }}</span>
      </template>

      <template #cell(actions)="{ item, index }">
        <div class="gl-flex gl-items-center gl-justify-end gl-gap-2">
          <clipboard-button
            v-if="item.publicKey"
            :text="item.publicKey"
            :title="copyPublicKeyTitle(item.name)"
            category="tertiary"
            size="small"
            data-testid="signing-key-copy-public-key"
          />
          <gl-disclosure-dropdown
            v-if="rowActions[index].length"
            :ref="rowActionsRef(index)"
            :toggle-id="rowToggleId(index)"
            :items="rowActions[index]"
            icon="ellipsis_v"
            :toggle-text="rowActionsLabel(item)"
            text-sr-only
            category="tertiary"
            no-caret
            placement="bottom-end"
          />
        </div>
      </template>
    </gl-table-lite>

    <template v-if="hasPages" #pagination>
      <gl-keyset-pagination
        v-bind="pageInfo"
        :disabled="paginationDisabled"
        @prev="$emit('prev', $event)"
        @next="$emit('next', $event)"
      />
    </template>
  </crud-component>
</template>
