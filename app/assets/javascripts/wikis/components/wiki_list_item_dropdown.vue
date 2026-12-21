<script>
import {
  GlDisclosureDropdown,
  GlDisclosureDropdownGroup,
  GlDisclosureDropdownItem,
  GlTooltipDirective,
} from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import csrf from '~/lib/utils/csrf';
import { __, s__, sprintf } from '~/locale';
import DeleteWikiModal from './delete_wiki_modal.vue';

export default {
  name: 'WikiListItemDropdown',
  components: {
    GlDisclosureDropdown,
    GlDisclosureDropdownGroup,
    GlDisclosureDropdownItem,
    DeleteWikiModal,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  provide() {
    return {
      wikiUrl: this.wikiUrl,
      pageHeading: this.pageHeading,
      csrfToken: csrf.token,
      pagePersisted: this.canDelete,
    };
  },
  props: {
    pageHeading: {
      type: String,
      required: true,
    },
    wikiUrl: {
      type: String,
      required: true,
    },
    historyUrl: {
      type: String,
      required: true,
    },
    canDelete: {
      type: Boolean,
      required: true,
    },
  },
  emits: ['shown', 'hidden'],
  data() {
    return {
      isDropdownVisible: false,
      deleteModalId: uniqueId('delete-wiki-modal-'),
    };
  },
  computed: {
    toggleText() {
      return sprintf(
        s__('Wiki|More actions for %{pageTitle}'),
        { pageTitle: this.pageHeading },
        false,
      );
    },
    tooltip() {
      return this.isDropdownVisible ? '' : __('More actions');
    },
    historyItem() {
      return {
        text: s__('Wiki|Page history'),
        href: this.historyUrl,
        extraAttrs: {
          'data-testid': 'wiki-list-item-history',
        },
      };
    },
  },
  methods: {
    onShown() {
      this.isDropdownVisible = true;
      this.$emit('shown');
    },
    onHidden() {
      this.isDropdownVisible = false;
      this.$emit('hidden');
    },
  },
};
</script>

<template>
  <gl-disclosure-dropdown
    v-gl-tooltip="tooltip"
    icon="ellipsis_v"
    category="tertiary"
    size="small"
    placement="bottom-end"
    no-caret
    text-sr-only
    :toggle-text="toggleText"
    data-testid="wiki-list-item-dropdown"
    @shown="onShown"
    @hidden="onHidden"
  >
    <gl-disclosure-dropdown-item :item="historyItem" icon="history" />

    <gl-disclosure-dropdown-group v-if="canDelete" bordered>
      <delete-wiki-modal show-as-dropdown-item return-to-current-page :modal-id="deleteModalId" />
    </gl-disclosure-dropdown-group>
  </gl-disclosure-dropdown>
</template>
