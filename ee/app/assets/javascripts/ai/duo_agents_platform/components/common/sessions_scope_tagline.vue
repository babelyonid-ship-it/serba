<script>
import { GlIcon, GlLink, GlSprintf, GlTruncate } from '@gitlab/ui';

export default {
  name: 'SessionsScopeTagline',
  components: {
    GlIcon,
    GlLink,
    GlSprintf,
    GlTruncate,
  },
  props: {
    projectName: {
      type: String,
      required: false,
      default: '',
    },
    projectWebPath: {
      type: String,
      required: false,
      default: '',
    },
    showSearchWindowNotice: {
      type: Boolean,
      required: false,
      default: false,
    },
    hint: {
      type: String,
      required: false,
      default: '',
    },
  },
};
</script>

<template>
  <p class="gl-mb-1 gl-px-4 gl-text-sm gl-text-subtle">
    <span class="gl-flex gl-overflow-x-clip">
      <span class="-gl-ml-5 gl-flex gl-min-w-0 gl-flex-wrap">
        <span
          v-if="projectName"
          class="gl-flex gl-min-w-0 gl-max-w-full gl-whitespace-nowrap gl-pl-5"
          data-testid="project-tagline"
        >
          <gl-sprintf :message="s__('DuoAgentPlatform|Showing sessions in %{project}')">
            <template #project>
              <span class="gl-ml-2 gl-flex gl-min-w-0 gl-items-center gl-gap-2">
                <gl-icon name="project" variant="subtle" :size="14" class="gl-shrink-0" />
                <gl-link :href="projectWebPath" class="gl-min-w-0 gl-text-inherit">
                  <gl-truncate
                    :text="projectName"
                    position="middle"
                    with-tooltip
                    class="hover:gl-underline"
                  />
                </gl-link>
              </span>
            </template>
          </gl-sprintf>
        </span>
        <span v-if="showSearchWindowNotice" class="gl-flex">
          <span aria-hidden="true" class="gl-w-5 gl-shrink-0 gl-text-center">·</span>
          <span data-testid="search-window-notice">{{
            s__('DuoAgentPlatform|Search only finds sessions created in the last 30 days.')
          }}</span>
        </span>
        <span role="status" class="gl-flex">
          <template v-if="hint">
            <span aria-hidden="true" class="gl-w-5 gl-shrink-0 gl-text-center">·</span>
            <span data-testid="scope-hint">{{ hint }}</span>
          </template>
        </span>
      </span>
    </span>
  </p>
</template>
