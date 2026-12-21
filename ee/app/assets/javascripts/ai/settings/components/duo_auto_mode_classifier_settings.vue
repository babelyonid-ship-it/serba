<script>
import { GlExperimentBadge, GlFormCheckbox } from '@gitlab/ui';
import HelpPageLink from '~/vue_shared/components/help_page_link/help_page_link.vue';
import HelpPopover from '~/vue_shared/components/help_popover.vue';

export default {
  name: 'DuoAutoModeClassifierSettings',
  components: {
    GlExperimentBadge,
    GlFormCheckbox,
    HelpPageLink,
    HelpPopover,
  },
  props: {
    // `null` means the setting was never saved, which reads as off.
    autoModeClassifierEnabled: {
      type: Boolean,
      required: false,
      default: null,
    },
    experimentFeaturesEnabled: {
      type: Boolean,
      required: true,
    },
    // False when auto mode is always off, so the classifier has nothing to review.
    autoModeEnabled: {
      type: Boolean,
      required: false,
      default: true,
    },
  },
  emits: ['change'],
  data() {
    return {
      localValue: null,
    };
  },
  computed: {
    savedValue() {
      return this.autoModeClassifierEnabled === true;
    },
    isAvailable() {
      return this.experimentFeaturesEnabled && this.autoModeEnabled;
    },
    checked() {
      if (!this.isAvailable) return false;

      return this.localValue ?? this.savedValue;
    },
    // A disabled checkbox shows off, so it must not save a pending change.
    valueToSave() {
      if (!this.isAvailable) return null;

      return this.localValue;
    },
  },
  watch: {
    valueToSave(value) {
      this.$emit('change', value);
    },
  },
  methods: {
    onChange(value) {
      this.localValue = value === this.savedValue ? null : value;
    },
  },
};
</script>
<template>
  <div>
    <gl-form-checkbox
      :checked="checked"
      :disabled="!isAvailable"
      data-testid="auto-mode-classifier-checkbox"
      @change="onChange"
    >
      <span class="gl-inline-flex gl-flex-wrap gl-items-center gl-gap-3">
        {{ s__('AiPowered|Review auto mode tool calls with a classifier') }}
        <span class="gl-inline-flex" @click.prevent>
          <help-popover :aria-label="s__('AiPowered|About the auto mode classifier')">
            {{
              s__(
                'AiPowered|Before auto mode runs a tool call, a classifier decides whether to run it, ask you, or block it.',
              )
            }}
            <help-page-link href="user/gitlab_duo_cli/use" anchor="auto-mode" target="_blank">{{
              s__('AiPowered|How does auto mode work?')
            }}</help-page-link>
          </help-popover>
        </span>
        <gl-experiment-badge type="beta" class="!gl-mx-0" />
      </span>
      <template #help>
        <span class="gl-block">
          {{
            s__(
              "AiPowered|The classifier sends the user's recent messages, the agent's recent tool calls, and the pending tool call to an OpenAI model. When this setting is off, auto mode runs tool calls without reviewing them first.",
            )
          }}
        </span>
        <span
          v-if="!experimentFeaturesEnabled"
          class="gl-block"
          data-testid="auto-mode-classifier-feature-preview-hint"
        >
          {{
            s__('AiPowered|To use this feature, turn on experiment and beta GitLab Duo features.')
          }}
        </span>
      </template>
    </gl-form-checkbox>
  </div>
</template>
