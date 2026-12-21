<script>
import {
  GlDisclosureDropdownItem,
  GlDisclosureDropdownGroup,
  GlDisclosureDropdown,
  GlTooltipDirective,
  GlToastMixin,
} from '@gitlab/ui';
import { __, s__, sprintf } from '~/locale';
import PromoteMilestoneModal from '~/milestones/components/promote_milestone_modal.vue';
import DeleteMilestoneModal from '~/milestones/components/delete_milestone_modal.vue';
import { ACTIONS_DROPDOWN_SIZES } from '~/milestones/constants';

const VARIANTS = {
  list: {
    icon: 'ellipsis_v',
    block: true,
    closeText: __('Close'),
    reopenText: __('Reopen'),
    stateItemClass: {},
  },
  detail: {
    icon: 'ellipsis_h',
    block: false,
    closeText: __('Close milestone'),
    reopenText: __('Reopen milestone'),
    // Keep in sync with the Close/Reopen button breakpoint in app/views/shared/milestones/_actions.html.haml
    stateItemClass: { '@md/panel:!gl-hidden': true },
  },
};

export default {
  name: 'MoreActionsDropdown',
  components: {
    GlDisclosureDropdownItem,
    GlDisclosureDropdownGroup,
    GlDisclosureDropdown,
    PromoteMilestoneModal,
    DeleteMilestoneModal,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  mixins: [GlToastMixin],
  inject: [
    'id',
    'title',
    'isActive',
    'showDelete',
    'isDetailPage',
    'milestoneUrl',
    'editUrl',
    'closeUrl',
    'reopenUrl',
    'promoteUrl',
    'groupName',
    'issueCount',
    'mergeRequestCount',
    'size',
  ],
  data() {
    return {
      isDropdownVisible: false,
      isDeleteModalVisible: false,
      isPromoteModalVisible: false,
    };
  },
  computed: {
    variant() {
      return VARIANTS[this.isDetailPage ? 'detail' : 'list'];
    },
    dropdownClasses() {
      if (this.isDetailPage) return [];

      return [
        'gl-relative gl-w-full @sm/panel:gl-w-auto',
        this.size === ACTIONS_DROPDOWN_SIZES.small ? 'gl-min-w-6' : 'gl-min-w-7',
      ];
    },
    copiedToClipboard() {
      return s__('Milestone|Milestone ID copied to clipboard.');
    },
    editItem() {
      return {
        text: __('Edit'),
        href: this.editUrl,
        extraAttrs: {
          'data-testid': 'milestone-edit-item',
        },
      };
    },
    promoteItem() {
      return {
        text: __('Promote'),
        extraAttrs: {
          'data-testid': 'milestone-promote-item',
        },
      };
    },
    closeItem() {
      return {
        text: this.variant.closeText,
        href: this.closeUrl,
        extraAttrs: {
          class: this.variant.stateItemClass,
          'data-testid': 'milestone-close-item',
          'data-method': 'put',
          rel: 'nofollow',
        },
      };
    },
    reopenItem() {
      return {
        text: this.variant.reopenText,
        href: this.reopenUrl,
        extraAttrs: {
          class: this.variant.stateItemClass,
          'data-testid': 'milestone-reopen-item',
          'data-method': 'put',
          rel: 'nofollow',
        },
      };
    },
    deleteItem() {
      return {
        text: __('Delete'),
        variant: 'danger',
        extraAttrs: {
          'data-testid': 'milestone-delete-item',
        },
      };
    },
    copyIdItem() {
      return {
        text: sprintf(s__('Milestone|Copy milestone ID: %{id}'), { id: this.id }),
        action: () => {
          this.$toast.show(this.copiedToClipboard);
        },
        extraAttrs: {
          'data-testid': 'copy-milestone-id',
          itemprop: 'identifier',
        },
      };
    },
    showDropdownTooltip() {
      return !this.isDropdownVisible ? this.$options.i18n.actionsLabel : '';
    },
    hasEditOptions() {
      return Boolean(this.closeUrl || this.reopenUrl || this.editUrl || this.promoteUrl);
    },
  },
  methods: {
    showDropdown() {
      this.isDropdownVisible = true;
    },
    hideDropdown() {
      this.isDropdownVisible = false;
    },
    setDeleteModalVisibility(visibility = false) {
      this.isDeleteModalVisible = visibility;
    },
    setPromoteModalVisibility(visibility = false) {
      this.isPromoteModalVisible = visibility;
    },
  },
  primaryAction: {
    text: s__('Milestones|Promote Milestone'),
    attributes: { variant: 'confirm' },
  },
  cancelAction: {
    text: __('Cancel'),
    attributes: {},
  },
  i18n: {
    actionsLabel: s__('Milestone|Milestone actions'),
  },
};
</script>

<template>
  <gl-disclosure-dropdown
    v-gl-tooltip="showDropdownTooltip"
    category="tertiary"
    :icon="variant.icon"
    placement="bottom-end"
    :block="variant.block"
    no-caret
    :toggle-text="$options.i18n.actionsLabel"
    text-sr-only
    :class="dropdownClasses"
    :size="size"
    data-testid="milestone-more-actions-dropdown-toggle"
    @shown="showDropdown"
    @hidden="hideDropdown"
  >
    <gl-disclosure-dropdown-item v-if="isActive && closeUrl" :item="closeItem" icon="issue-close" />
    <gl-disclosure-dropdown-item v-else-if="reopenUrl" :item="reopenItem" icon="redo" />

    <gl-disclosure-dropdown-item v-if="editUrl" :item="editItem" icon="pencil" />

    <gl-disclosure-dropdown-item
      v-if="promoteUrl"
      :item="promoteItem"
      icon="level-up"
      @action="setPromoteModalVisibility(true)"
    />

    <gl-disclosure-dropdown-group
      :bordered="hasEditOptions"
      :class="{ '!gl-border-t-dropdown': hasEditOptions }"
    >
      <gl-disclosure-dropdown-item
        :item="copyIdItem"
        icon="copy-to-clipboard"
        :data-clipboard-text="id"
      />
    </gl-disclosure-dropdown-group>

    <gl-disclosure-dropdown-group v-if="showDelete" bordered class="!gl-border-t-dropdown">
      <gl-disclosure-dropdown-item
        :item="deleteItem"
        icon="remove"
        @action="setDeleteModalVisibility(true)"
      />
    </gl-disclosure-dropdown-group>
  </gl-disclosure-dropdown>

  <promote-milestone-modal
    :visible="isPromoteModalVisible"
    :milestone-title="title"
    :promote-url="promoteUrl"
    :group-name="groupName"
    @promotion-modal-visible="setPromoteModalVisibility"
  />

  <delete-milestone-modal
    :visible="isDeleteModalVisible"
    :issue-count="issueCount"
    :merge-request-count="mergeRequestCount"
    :milestone-title="title"
    :milestone-url="milestoneUrl"
    @delete-modal-visible="setDeleteModalVisibility"
  />
</template>
