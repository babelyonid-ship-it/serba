<script>
import { n__, sprintf } from '~/locale';
import SettingsSection from '~/vue_shared/components/settings/settings_section.vue';
import RuleCheckbox from './rule_checkbox.vue';

export default {
  name: 'ProvidersSettingsSection',
  components: {
    RuleCheckbox,
    SettingsSection,
  },
  props: {
    models: {
      type: Array,
      required: true,
    },
    blockedProviders: {
      type: Array,
      required: true,
    },
  },
  emits: ['change'],
  computed: {
    options() {
      const providers = [...new Set(this.models.flatMap(({ providers: list }) => list))];

      return providers
        .sort((a, b) => a.localeCompare(b))
        .map((provider) => {
          const count = this.models.filter(({ providers: list }) => list.includes(provider)).length;

          return {
            provider,
            help: sprintf(
              n__(
                'ModelBoundary|Serves %{count} model',
                'ModelBoundary|Serves %{count} models',
                count,
              ),
              { count },
              false,
            ),
          };
        });
    },
  },
  methods: {
    isAllowed(provider) {
      return !this.blockedProviders.includes(provider);
    },
  },
};
</script>

<template>
  <settings-section
    :heading="s__('ModelBoundary|Providers')"
    :description="
      s__(
        'ModelBoundary|Choose which providers can run requests. The AI Gateway only sends requests to allowed providers, including requests from load balancing.',
      )
    "
  >
    <div
      class="gl-grid gl-grid-cols-1 gl-gap-x-6 gl-gap-y-4 @sm/panel:gl-grid-cols-2 @md/panel:gl-grid-cols-3 @lg/panel:gl-grid-cols-4"
    >
      <rule-checkbox
        v-for="option in options"
        :key="option.provider"
        :label="option.provider"
        :help="option.help"
        :checked="isAllowed(option.provider)"
        @change="$emit('change', option.provider, $event)"
      />
    </div>
  </settings-section>
</template>
