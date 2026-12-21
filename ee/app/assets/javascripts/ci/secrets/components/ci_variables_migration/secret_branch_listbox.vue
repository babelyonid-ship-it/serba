<script>
import {
  GlCollapsibleListbox,
  GlCollapsibleListboxFooter,
  GlCollapsibleListboxFooterButton,
  GlIcon,
} from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { s__, sprintf } from '~/locale';
import { ALL_BRANCHES_OPTION } from '../../constants';

export default {
  name: 'SecretBranchListbox',
  components: {
    GlCollapsibleListbox,
    GlCollapsibleListboxFooter,
    GlCollapsibleListboxFooterButton,
    GlIcon,
  },
  props: {
    branchOptions: {
      type: Array,
      required: true,
    },
    selected: {
      type: String,
      required: true,
    },
    secretName: {
      type: String,
      required: true,
    },
  },
  emits: ['select'],
  data() {
    return {
      searchTerm: '',
      labelId: uniqueId('secret-branch-label-'),
      toggleId: uniqueId('secret-branch-toggle-'),
    };
  },
  computed: {
    items() {
      const term = this.searchTerm.trim().toLowerCase();

      return this.branchOptions
        .filter((branch) => branch.toLowerCase().includes(term))
        .map((branch) => ({ value: branch, text: branch }));
    },
    toggleText() {
      return this.selected === ALL_BRANCHES_OPTION.value
        ? s__('SecretsManagerMigration|All branches')
        : this.selected;
    },
    label() {
      return sprintf(
        s__('SecretsManagerMigration|Branches for %{name}'),
        { name: this.secretName },
        false,
      );
    },
  },
  methods: {
    selectAllBranches() {
      this.$emit('select', ALL_BRANCHES_OPTION.value);
      this.$refs.listbox.closeAndFocus();
    },
  },
};
</script>

<template>
  <div>
    <span :id="labelId" class="gl-sr-only">{{ label }}</span>
    <gl-collapsible-listbox
      ref="listbox"
      :items="items"
      :selected="selected"
      :toggle-text="toggleText"
      :toggle-id="toggleId"
      :toggle-aria-labelled-by="`${labelId} ${toggleId}`"
      :header-text="s__('SecretsManagerMigration|Protected branches')"
      :search-placeholder="s__('SecretsManagerMigration|Search branches')"
      :no-results-text="s__('SecretsManagerMigration|No matching branches found')"
      icon="branch"
      searchable
      block
      @search="searchTerm = $event"
      @select="$emit('select', $event)"
    >
      <template #footer>
        <gl-collapsible-listbox-footer>
          <gl-collapsible-listbox-footer-button
            class="!gl-h-auto !gl-py-3 gl-text-left"
            data-testid="all-branches-button"
            @click="selectAllBranches"
          >
            <span class="gl-flex gl-items-start gl-gap-3">
              <gl-icon name="warning" variant="warning" class="gl-mt-1 gl-shrink-0" />
              <span class="gl-flex gl-flex-col gl-gap-1">
                <span>{{ s__('SecretsManagerMigration|All branches in this project') }}</span>
                <span class="gl-whitespace-normal gl-text-sm gl-text-subtle">
                  {{
                    s__(
                      'SecretsManagerMigration|Includes protected and unprotected branches in the project.',
                    )
                  }}
                </span>
              </span>
            </span>
          </gl-collapsible-listbox-footer-button>
        </gl-collapsible-listbox-footer>
      </template>
    </gl-collapsible-listbox>
  </div>
</template>
