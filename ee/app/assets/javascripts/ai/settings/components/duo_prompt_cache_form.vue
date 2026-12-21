<script>
import { GlSprintf, GlFormCheckbox, GlPopover, GlLink } from '@gitlab/ui';
import { helpPagePath } from '~/helpers/help_page_helper';

export default {
  name: 'DuoPromptCacheForm',
  components: {
    GlSprintf,
    GlFormCheckbox,
    GlPopover,
    GlLink,
  },
  inject: ['arePromptCacheSettingsAllowed'],
  props: {
    disabledCheckbox: {
      type: Boolean,
      required: true,
    },
    promptCacheEnabled: {
      type: Boolean,
      required: true,
    },
    // Renders the title as a heading at the level the redesigned group settings use.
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
  },
  emits: ['change'],
  data() {
    return {
      cacheEnabled: this.promptCacheEnabled,
    };
  },
  methods: {
    checkboxChanged() {
      this.$emit('change', this.cacheEnabled);
    },
  },
  promptCacheHelpPath: helpPagePath('user/project/repository/code_suggestions/_index.md', {
    anchor: '#prompt-caching',
  }),
};
</script>
<template>
  <div v-if="arePromptCacheSettingsAllowed">
    <component :is="sectionedHeadingTag" v-if="sectioned" class="gl-heading-4 gl-mb-5 gl-mt-6">
      {{ __('Prompt cache') }}
    </component>
    <h5 v-else>{{ __('Prompt cache') }}</h5>
    <gl-form-checkbox
      v-model="cacheEnabled"
      data-testid="use-prompt-cache-checkbox"
      :disabled="disabledCheckbox"
      @change="checkboxChanged"
    >
      <span id="duo-prompt-cache-checkbox-label">{{
        s__('AiPowered|Turn on prompt caching')
      }}</span>
      <template #help>
        <gl-sprintf
          :message="
            s__(
              'AiPowered|Use prompt caching to improve GitLab Duo performance. %{linkStart}What is prompt caching%{linkEnd}?',
            )
          "
        >
          <template #link="{ content }">
            <gl-link :href="$options.promptCacheHelpPath" target="_blank">{{ content }}</gl-link>
          </template>
        </gl-sprintf>
      </template>
    </gl-form-checkbox>
    <gl-popover v-if="disabledCheckbox" target="duo-prompt-cache-checkbox-label">
      <template #title>{{ s__('AiPowered|Setting unavailable') }}</template>
      <span data-testid="duo-prompt-cache-popover">
        {{ s__('AiPowered|When GitLab Duo is not available, prompt caching cannot be turned on.') }}
      </span>
    </gl-popover>
  </div>
</template>
