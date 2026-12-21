<script>
import { n__, s__, sprintf } from '~/locale';
import SettingsSection from '~/vue_shared/components/settings/settings_section.vue';
import { PROVENANCE_COUNTRIES } from '../utils';
import RuleCheckbox from './rule_checkbox.vue';

const MAX_LISTED_MODELS = 3;

// One whole string per country: a country's name changes with the sentence around it in many languages.
const EXCLUDE_LABELS = {
  CN: s__('ModelBoundary|Exclude models developed in China'),
  US: s__('ModelBoundary|Exclude models developed in the United States'),
};

export default {
  name: 'ProvenanceSettingsSection',
  components: {
    RuleCheckbox,
    SettingsSection,
  },
  props: {
    models: {
      type: Array,
      required: true,
    },
    excludedCountries: {
      type: Array,
      required: true,
    },
  },
  emits: ['change'],
  computed: {
    options() {
      return PROVENANCE_COUNTRIES.map((country) => {
        const covered = this.models.filter(({ developerCountry }) => developerCountry === country);

        return {
          country,
          label: EXCLUDE_LABELS[country],
          help:
            covered.length > MAX_LISTED_MODELS
              ? sprintf(
                  n__(
                    'ModelBoundary|%{count} model',
                    'ModelBoundary|%{count} models',
                    covered.length,
                  ),
                  {
                    count: covered.length,
                  },
                  false,
                )
              : covered.map(({ name }) => name).join(', '),
        };
      });
    },
  },
  methods: {
    isExcluded(country) {
      return this.excludedCountries.includes(country);
    },
  },
};
</script>

<template>
  <settings-section :heading="s__('ModelBoundary|Provenance')">
    <template #description>{{
      s__('ModelBoundary|Exclude models by the country where they were developed.')
    }}</template>
    <div class="gl-flex gl-flex-col gl-gap-4">
      <rule-checkbox
        v-for="option in options"
        :key="option.country"
        :label="option.label"
        :help="option.help"
        :checked="isExcluded(option.country)"
        @change="$emit('change', option.country, $event)"
      />
    </div>
  </settings-section>
</template>
