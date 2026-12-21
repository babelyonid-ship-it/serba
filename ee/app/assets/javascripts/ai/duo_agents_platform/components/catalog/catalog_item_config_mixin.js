import { __, s__, sprintf } from '~/locale';
import glAbilitiesMixin from '~/vue_shared/mixins/gl_abilities_mixin';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import {
  AI_CATALOG_CONSUMER_KIND_DIRECT,
  AI_CATALOG_CONSUMER_KIND_INHERITANCE,
  AI_CATALOG_CONSUMER_LABELS,
  AI_CATALOG_CONSUMER_TYPE_GROUP,
  AI_CATALOG_CONSUMER_TYPE_PROJECT,
  AI_CATALOG_TYPE_AGENT,
  AI_CATALOG_TYPE_THIRD_PARTY_FLOW,
  TRACK_EVENT_AI_AGENTS_EMPTY_STATE_CTA,
  TRACK_LABEL_BUY_CREDITS,
  TRACK_LABEL_EXPLORE_AI_CATALOG,
  TRACK_LABEL_LEARN_ABOUT_CREDITS,
} from 'ee/ai/catalog/constants';
import { getRegistryItem, itemTypeValidator } from 'ee/ai/catalog/item_type_registry';
import { isItemTypeEnabledInDuoSettings } from 'ee/ai/catalog/permissions';
import { itemTypeDisabledAlertLink } from 'ee/ai/catalog/utils';

/**
 * Everything the namespace-scoped catalog lists derive from a single `itemType`:
 * permissions, labels, empty states and list config. Declaring the mixin gives a
 * component the `itemType` prop plus every computed below.
 */
export default {
  mixins: [glAbilitiesMixin(), glFeatureFlagsMixin()],
  inject: {
    isProjectNamespace: {},
    isGroupNamespace: {
      default: false,
    },
    projectId: {
      default: null,
    },
    rootGroupId: {
      default: null,
    },
    groupId: {
      default: null,
    },
    exploreAiCatalogAgentsPath: {
      default: '',
    },
    exploreAiCatalogFlowsPath: {
      default: '',
    },
    exploreAiCatalogSkillsPath: {
      default: '',
    },
    duoSettings: {
      default: {},
    },
    onFreePlan: {
      default: false,
    },
    canPurchaseCredits: {
      default: false,
    },
    buyCreditsPath: {
      default: '',
    },
    learnAboutCreditsPath: {
      default: '',
    },
  },
  props: {
    itemType: {
      type: String,
      required: true,
      validator: itemTypeValidator,
    },
  },
  computed: {
    itemRegistry() {
      return getRegistryItem(this.itemType);
    },
    indexConfig() {
      return this.itemRegistry.index;
    },
    effectiveGroupId() {
      return this.projectId ? this.rootGroupId : this.groupId;
    },
    canAdmin() {
      return Boolean(this.glAbilities.adminAiCatalogItem);
    },
    canAdminConsumer() {
      return Boolean(this.glAbilities.adminAiCatalogItemConsumer);
    },
    resolvedItemTypes() {
      if (this.itemType === AI_CATALOG_TYPE_AGENT && this.glFeatures.aiCatalogThirdPartyFlows) {
        return [AI_CATALOG_TYPE_AGENT, AI_CATALOG_TYPE_THIRD_PARTY_FLOW];
      }
      return [this.itemType];
    },
    disabledItemTypeMessages() {
      return this.resolvedItemTypes
        .filter(
          (itemType) =>
            !isItemTypeEnabledInDuoSettings({ duoSettings: this.duoSettings, itemType }),
        )
        .map((itemType) => {
          const { itemTypeDisabledAlert, itemTypeDisabledCanAdminAlert } =
            getRegistryItem(itemType).index;
          const message = this.canAdmin ? itemTypeDisabledCanAdminAlert : itemTypeDisabledAlert;
          return itemTypeDisabledAlertLink(message, this.duoSettings.duoSettingsPath);
        });
    },
    namespaceTypeLabel() {
      return this.isProjectNamespace
        ? AI_CATALOG_CONSUMER_LABELS[AI_CATALOG_CONSUMER_TYPE_PROJECT]
        : AI_CATALOG_CONSUMER_LABELS[AI_CATALOG_CONSUMER_TYPE_GROUP];
    },
    disableableConsumerKind() {
      if (this.isProjectNamespace) return AI_CATALOG_CONSUMER_KIND_DIRECT;
      if (this.isGroupNamespace) return AI_CATALOG_CONSUMER_KIND_INHERITANCE;
      return null;
    },
    itemTypeConfigEnabled() {
      return {
        disableActionItem: {
          showActionItem: (item) =>
            item.itemConsumer?.consumerKind === this.disableableConsumerKind &&
            this.indexConfig.showActionItem(item, this.canAdminConsumer, {
              isGroupNamespace: this.isGroupNamespace,
            }),
          text: __('Disable'),
          confirmTitle: sprintf(this.itemRegistry.disable.confirmTitleTemplate, {
            namespaceType: this.namespaceTypeLabel,
          }),
          confirmMessage: this.isProjectNamespace
            ? this.itemRegistry.disable.confirmMessageProject
            : this.itemRegistry.disable.confirmMessageGroup,
        },
      };
    },
    isFreePlanEmptyState() {
      // The free-plan credits empty state is agent-specific; other types keep the generic one.
      return this.onFreePlan && this.itemType === AI_CATALOG_TYPE_AGENT;
    },
    emptyState() {
      const emptyState = {
        title: sprintf(this.indexConfig.emptyStateTitleTemplate, {
          namespaceType: this.namespaceTypeLabel,
        }),
        description: this.indexConfig.emptyStateDescription,
        buttonText: s__('AICatalog|Explore the AI Catalog'),
        // Project lists switch to the AI Catalog tab instead of navigating away.
        buttonHref: this.isProjectNamespace ? null : this.exploreAiCatalogPath,
      };

      if (!this.isFreePlanEmptyState) {
        return emptyState;
      }

      return {
        ...emptyState,
        title: s__('AICatalog|Automate tasks with agents'),
        description: this.canPurchaseCredits
          ? s__(
              "AICatalog|Buy credits to start using agents or browse the AI Catalog to see what's available.",
            )
          : s__(
              "AICatalog|Agents run on credits. Ask your group Owner to buy credits, or browse the AI Catalog to see what's available.",
            ),
        buttonTrackingLabel: TRACK_LABEL_EXPLORE_AI_CATALOG,
        primaryButtonText: this.canPurchaseCredits
          ? s__('AICatalog|Buy credits')
          : s__('AICatalog|Learn about credits'),
        primaryButtonHref: this.canPurchaseCredits
          ? this.buyCreditsPath
          : this.learnAboutCreditsPath,
        primaryButtonTrackingLabel: this.canPurchaseCredits
          ? TRACK_LABEL_BUY_CREDITS
          : TRACK_LABEL_LEARN_ABOUT_CREDITS,
        trackingEvent: TRACK_EVENT_AI_AGENTS_EMPTY_STATE_CTA,
      };
    },
    exploreAiCatalogPath() {
      return this[this.indexConfig.explorePathKey];
    },
    testIdSlug() {
      return `${this.itemType.toLowerCase()}s`;
    },
  },
};
