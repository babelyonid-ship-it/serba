<script>
import { DATA_PRIVACY_HEADINGS_DEFAULT } from '../constants';
import DomainListCard from './domain_list_card.vue';
import NetworkAccessSettingsForm from './network_access_settings_form.vue';

export default {
  name: 'NetworkAccessSettings',

  components: {
    DomainListCard,
    NetworkAccessSettingsForm,
  },

  inject: {
    dataPrivacyHeadings: { default: () => DATA_PRIVACY_HEADINGS_DEFAULT },
  },

  props: {
    groupFullPath: {
      type: String,
      required: false,
      default: null,
    },
    includeRecommendedAllowedDomains: {
      type: Boolean,
      required: true,
    },
    allowAllUnixSockets: {
      type: Boolean,
      required: true,
    },
    allowProjectExtension: {
      type: Boolean,
      required: true,
    },
    disabledCheckbox: {
      type: Boolean,
      required: false,
      default: false,
    },
  },

  emits: [
    'include-recommended-allowed-domains-changed',
    'allow-all-unix-sockets-changed',
    'allow-project-extension-changed',
  ],

  computed: {
    headingTag() {
      return this.dataPrivacyHeadings.networkAccessHeadingTag;
    },
    headingClass() {
      return this.dataPrivacyHeadings.networkAccessHeadingClass;
    },
    // Shows Allowed domains and Blocked domains as labels, not headings, so they stay out of the
    // page outline of the redesigned layout. The list cards become the headings under Network access.
    labelDomainLists() {
      return this.dataPrivacyHeadings.labelDomainLists;
    },
    domainListTitleTag() {
      return this.labelDomainLists ? 'p' : this.subheadingTag;
    },
    domainListCardTitleTag() {
      // Without labels, each card sits under its Allowed domains or Blocked domains heading.
      return this.labelDomainLists ? this.subheadingTag : this.headingTagBelow(2);
    },
    domainListTitleClass() {
      return this.labelDomainLists ? 'gl-font-bold' : 'gl-heading-5';
    },
    subheadingTag() {
      return this.headingTagBelow(1);
    },
  },

  methods: {
    headingTagBelow(levels) {
      return `h${Number(this.headingTag[1]) + levels}`;
    },
  },
};
</script>

<template>
  <div class="gl-my-4">
    <component :is="headingTag" :class="headingClass" class="gl-mb-5">
      {{ s__('AiPowered|Network access') }}
    </component>

    <network-access-settings-form
      :include-recommended-allowed-domains="includeRecommendedAllowedDomains"
      :allow-all-unix-sockets="allowAllUnixSockets"
      :allow-project-extension="allowProjectExtension"
      :disabled-checkbox="disabledCheckbox"
      @include-recommended-allowed-domains-changed="
        $emit('include-recommended-allowed-domains-changed', $event)
      "
      @allow-all-unix-sockets-changed="$emit('allow-all-unix-sockets-changed', $event)"
      @allow-project-extension-changed="$emit('allow-project-extension-changed', $event)"
    />

    <component :is="domainListTitleTag" :class="domainListTitleClass" class="gl-mb-5">
      {{ s__('AiPowered|Allowed domains') }}
    </component>

    <domain-list-card
      domain-type="ALLOWED"
      :title="s__('AiPowered|Allowlist')"
      :empty-state-text="s__('AiPowered|No allowlist entries.')"
      :error-text="s__('AiPowered|Failed to load allowlist domains.')"
      :group-full-path="groupFullPath"
      :title-tag="domainListCardTitleTag"
      data-testid="allowlist-card"
    />

    <component :is="domainListTitleTag" :class="domainListTitleClass" class="gl-mb-2 gl-mt-5">
      {{ s__('AiPowered|Blocked domains') }}
    </component>
    <p class="gl-text-subtle">
      {{
        s__(
          'AiPowered|Domains in the denylist are always blocked, even if they appear in the allowlist.',
        )
      }}
    </p>
    <domain-list-card
      domain-type="DENIED"
      :title="s__('AiPowered|Denylist')"
      :empty-state-text="s__('AiPowered|No denylist entries.')"
      :error-text="s__('AiPowered|Failed to load denylist domains.')"
      :group-full-path="groupFullPath"
      :title-tag="domainListCardTitleTag"
      data-testid="denylist-card"
    />
  </div>
</template>
