<script>
import { GlExperimentBadge, GlFormCheckbox } from '@gitlab/ui';
import HelpPageLink from '~/vue_shared/components/help_page_link/help_page_link.vue';
import HelpPopover from '~/vue_shared/components/help_popover.vue';

export default {
  name: 'DuoModelRoutingSettings',
  components: {
    GlExperimentBadge,
    GlFormCheckbox,
    HelpPageLink,
    HelpPopover,
  },
  props: {
    sectioned: {
      type: Boolean,
      required: false,
      default: false,
    },
    sectionedHeadingTag: {
      type: String,
      required: false,
      default: 'h3',
      validator: (value) => ['h2', 'h3', 'h4'].includes(value),
    },
    // `null` means the setting was never saved.
    autoModelRoutingEnabled: {
      type: Boolean,
      required: false,
      default: null,
    },
    experimentFeaturesEnabled: {
      type: Boolean,
      required: true,
    },
  },
  emits: ['change'],
  data() {
    return {
      // The backend turns Auto on only when the saved Feature preview goes from off to on.
      initialExperimentFeaturesEnabled: this.experimentFeaturesEnabled,
      featurePreviewTurnedOn: false,
      localValue: null,
    };
  },
  computed: {
    // Turning Feature preview on checks Auto when Auto was never set.
    defaultChecked() {
      return this.autoModelRoutingEnabled ?? this.featurePreviewTurnedOn;
    },
    checked() {
      if (!this.experimentFeaturesEnabled) return false;

      return this.localValue ?? this.defaultChecked;
    },
    // `null` means there is nothing to save. A disabled checkbox saves nothing.
    valueToSave() {
      if (!this.experimentFeaturesEnabled) return null;

      const savedByBackend = this.autoModelRoutingEnabled ?? !this.initialExperimentFeaturesEnabled;
      return this.checked === savedByBackend ? null : this.checked;
    },
  },
  watch: {
    experimentFeaturesEnabled(enabled) {
      if (enabled) this.featurePreviewTurnedOn = true;
    },
    // The default changes with Feature preview, so emit on that change too.
    valueToSave(value) {
      this.$emit('change', value);
    },
  },
  methods: {
    onChange(value) {
      // Only a value that differs from the default is an explicit choice.
      this.localValue = value === this.defaultChecked ? null : value;
    },
  },
};
</script>
<template>
  <div>
    <component
      :is="sectioned ? sectionedHeadingTag : 'h2'"
      :class="sectioned ? 'gl-heading-4 gl-mb-2 gl-mt-6' : 'gl-heading-3 gl-mb-2 gl-mt-6'"
    >
      {{ s__('AiPowered|Model routing') }}
    </component>
    <p class="gl-text-subtle">
      {{ s__('AiPowered|Control how GitLab selects a model when a feature has no pinned model.') }}
    </p>
    <gl-form-checkbox
      :checked="checked"
      :disabled="!experimentFeaturesEnabled"
      data-testid="auto-model-routing-checkbox"
      @change="onChange"
    >
      <span class="gl-inline-flex gl-flex-wrap gl-items-center gl-gap-3">
        {{ s__('AiPowered|Allow auto model routing for GitLab Duo Developer') }}
        <span class="gl-inline-flex" @click.prevent>
          <help-popover :aria-label="s__('AiPowered|About auto model routing')">
            {{
              s__(
                'AiPowered|Allow GitLab to select and change models automatically for GitLab Duo Developer.',
              )
            }}
            <help-page-link
              href="user/duo_agent_platform/model_selection"
              anchor="used-models"
              target="_blank"
              >{{ s__('AiPowered|Which models does GitLab use?') }}</help-page-link
            >
          </help-popover>
        </span>
        <gl-experiment-badge type="experiment" class="!gl-mx-0" />
      </span>
      <template #help>
        <span class="gl-block">
          {{
            s__(
              'AiPowered|GitLab routes each GitLab Duo Developer session to a suitable model. The model you select for GitLab Duo Developer is not affected.',
            )
          }}
        </span>
        <span
          v-if="!experimentFeaturesEnabled"
          class="gl-block"
          data-testid="auto-model-routing-feature-preview-hint"
        >
          {{
            s__('AiPowered|To use this feature, turn on experiment and beta GitLab Duo features.')
          }}
        </span>
      </template>
    </gl-form-checkbox>
  </div>
</template>
