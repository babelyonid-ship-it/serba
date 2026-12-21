<script>
import { n__, sprintf } from '~/locale';
import SettingsSection from '~/vue_shared/components/settings/settings_section.vue';
import RuleCheckbox from './rule_checkbox.vue';

export default {
  name: 'FamiliesSettingsSection',
  components: {
    RuleCheckbox,
    SettingsSection,
  },
  props: {
    models: {
      type: Array,
      required: true,
    },
    blockedFamilies: {
      type: Array,
      required: true,
    },
  },
  emits: ['change'],
  computed: {
    options() {
      const families = [...new Set(this.models.map(({ family }) => family).filter(Boolean))];

      return families
        .sort((a, b) => a.localeCompare(b))
        .map((family) => {
          const count = this.models.filter((model) => model.family === family).length;

          return {
            family,
            help: sprintf(
              n__('ModelBoundary|%{count} model', 'ModelBoundary|%{count} models', count),
              {
                count,
              },
              false,
            ),
          };
        });
    },
  },
  methods: {
    isAllowed(family) {
      return !this.blockedFamilies.includes(family);
    },
  },
};
</script>

<template>
  <settings-section
    :heading="s__('ModelBoundary|Model families')"
    :description="
      s__(
        'ModelBoundary|Allow or block every model from a lab. Blocking a family also removes its models from load-balanced pools.',
      )
    "
  >
    <div
      class="gl-grid gl-grid-cols-1 gl-gap-x-6 gl-gap-y-4 @sm/panel:gl-grid-cols-2 @md/panel:gl-grid-cols-3 @lg/panel:gl-grid-cols-4"
    >
      <rule-checkbox
        v-for="option in options"
        :key="option.family"
        :label="option.family"
        :help="option.help"
        :checked="isAllowed(option.family)"
        @change="$emit('change', option.family, $event)"
      />
    </div>
  </settings-section>
</template>
