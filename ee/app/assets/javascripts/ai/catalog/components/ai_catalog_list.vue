<script>
import { GlAlert, GlButton, GlKeysetPagination, GlSprintf } from '@gitlab/ui';
import EMPTY_SVG_URL from '@gitlab/svgs/dist/illustrations/empty-state/empty-ai-catalog-md.svg?url';
import { __, s__ } from '~/locale';
import SafeHtml from '~/vue_shared/directives/safe_html';
import ConfirmActionModal from '~/vue_shared/components/confirm_action_modal.vue';
import ResourceListsEmptyState from '~/vue_shared/components/resource_lists/empty_state.vue';
import EmptyResult, { TYPES as EMPTY_RESULT_TYPES } from '~/vue_shared/components/empty_result.vue';
import AiCatalogListItem from './ai_catalog_list_item.vue';
import AiCatalogListSkeleton from './ai_catalog_list_skeleton.vue';

export default {
  name: 'AiCatalogList',
  components: {
    GlAlert,
    AiCatalogListItem,
    AiCatalogListSkeleton,
    ConfirmActionModal,
    EmptyResult,
    GlButton,
    GlKeysetPagination,
    GlSprintf,
    ResourceListsEmptyState,
  },
  directives: {
    SafeHtml,
  },
  props: {
    items: {
      type: Array,
      required: true,
    },
    pageInfo: {
      type: Object,
      required: true,
    },
    isLoading: {
      type: Boolean,
      required: true,
    },
    itemTypeConfig: {
      type: Object,
      required: false,
      default: () => ({}),
    },
    disabledItemTypeMessages: {
      type: Array,
      required: false,
      default: () => [],
    },
    disableFn: {
      type: Function,
      required: false,
      default: undefined,
    },
    search: {
      type: String,
      required: false,
      default: '',
    },
    hasFilters: {
      type: Boolean,
      required: false,
      default: false,
    },
    // { title, description, buttonText, buttonHref, buttonTrackingLabel,
    //   primaryButtonText, primaryButtonHref, primaryButtonTrackingLabel, trackingEvent }
    emptyState: {
      type: Object,
      required: true,
    },
  },
  emits: ['empty-state-click', 'next-page', 'prev-page'],
  data() {
    return {
      itemToDisable: null,
    };
  },
  computed: {
    hasActionItems() {
      return Boolean(this.itemTypeConfig.disableActionItem || this.itemTypeConfig.actionItems);
    },
    disableActionItem() {
      return this.itemTypeConfig.disableActionItem || {};
    },
    disableActionText() {
      return this.disableActionItem.text || __('Disable');
    },
    hasPrimaryButton() {
      return Boolean(this.emptyState.primaryButtonText);
    },
    exploreButtonVariant() {
      return this.hasPrimaryButton ? 'default' : 'confirm';
    },
  },
  methods: {
    async disableItem() {
      await this.disableFn?.(this.itemToDisable);

      this.itemToDisable = null;
    },
  },
  EMPTY_SVG_URL,
  EMPTY_RESULT_TYPES,
  SEARCH_HINT: s__(
    'AICatalog|Search matches names and descriptions only. Project, visibility and item type are not searched.',
  ),
};
</script>

<template>
  <!--
    Set typography explicitly: this list renders both inside GlTabs and outside it
    (Explore page), so it can't rely on inheriting line-height and font-size from
    whatever container it's placed in.
  -->
  <div class="gl-text-base gl-leading-normal gl-text-default">
    <template v-if="disabledItemTypeMessages.length > 0">
      <gl-alert
        v-for="message in disabledItemTypeMessages"
        :key="message"
        data-testid="disabled-type-alert"
        class="gl-my-5"
        :dismissible="false"
      >
        <span v-safe-html="message"></span>
      </gl-alert>
    </template>

    <ai-catalog-list-skeleton v-if="isLoading" :show-right-element="hasActionItems" />

    <template v-else-if="items.length > 0">
      <ul class="gl-list-none gl-p-0">
        <ai-catalog-list-item
          v-for="item in items"
          :key="item.id"
          :item="item"
          :item-type-config="itemTypeConfig"
          @disable="itemToDisable = item"
        />
      </ul>

      <gl-keyset-pagination
        v-bind="pageInfo"
        class="gl-mt-5 gl-flex gl-justify-center"
        @prev="$emit('prev-page')"
        @next="$emit('next-page')"
      />

      <confirm-action-modal
        v-if="itemToDisable"
        modal-id="disable-item-modal"
        variant="danger"
        :title="disableActionItem.confirmTitle"
        :action-fn="disableItem"
        :action-text="disableActionText"
        @close="itemToDisable = null"
      >
        <gl-sprintf :message="disableActionItem.confirmMessage">
          <template #name>
            <strong class="gl-wrap-anywhere">{{ itemToDisable.name }}</strong>
          </template>
        </gl-sprintf>
      </confirm-action-modal>
    </template>

    <template v-else>
      <slot name="empty-state">
        <empty-result
          v-if="hasFilters"
          :type="$options.EMPTY_RESULT_TYPES.filter"
          :search="search"
          :search-hint="$options.SEARCH_HINT"
        />
        <resource-lists-empty-state
          v-else
          :title="emptyState.title"
          :description="emptyState.description"
          :svg-path="$options.EMPTY_SVG_URL"
          :search="search"
          :search-hint="$options.SEARCH_HINT"
        >
          <template
            v-if="emptyState.primaryButtonText || emptyState.buttonHref || emptyState.buttonText"
            #actions
          >
            <div class="gl-flex gl-justify-center gl-gap-3">
              <gl-button
                v-if="emptyState.primaryButtonText"
                variant="confirm"
                :href="emptyState.primaryButtonHref"
                :data-event-tracking="
                  emptyState.primaryButtonTrackingLabel && emptyState.trackingEvent
                "
                :data-event-label="emptyState.primaryButtonTrackingLabel"
                data-testid="empty-state-primary-action"
              >
                {{ emptyState.primaryButtonText }}
              </gl-button>
              <gl-button
                v-if="emptyState.buttonHref"
                :variant="exploreButtonVariant"
                :href="emptyState.buttonHref"
                :data-event-tracking="emptyState.buttonTrackingLabel && emptyState.trackingEvent"
                :data-event-label="emptyState.buttonTrackingLabel"
                data-testid="empty-state-action"
              >
                {{ emptyState.buttonText }}
              </gl-button>
              <gl-button
                v-else-if="emptyState.buttonText"
                :variant="exploreButtonVariant"
                :data-event-tracking="emptyState.buttonTrackingLabel && emptyState.trackingEvent"
                :data-event-label="emptyState.buttonTrackingLabel"
                data-testid="empty-state-action"
                @click="$emit('empty-state-click')"
              >
                {{ emptyState.buttonText }}
              </gl-button>
            </div>
          </template>
        </resource-lists-empty-state>
      </slot>
    </template>
  </div>
</template>
