<script>
import { GlCard } from '@gitlab/ui';

export default {
  name: 'ClaudeAboutCard',
  components: {
    GlCard,
  },
};
</script>

<template>
  <section aria-labelledby="claude-about-heading" data-testid="claude-about">
    <gl-card body-class="gl-p-0">
      <template #header>
        <h2 id="claude-about-heading" class="gl-heading-5 gl-mb-0">
          {{ s__('AiGovernance|About Claude integration') }}
        </h2>
      </template>
      <dl class="gl-m-0">
        <div class="gl-flex gl-flex-wrap gl-gap-x-5 gl-gap-y-1 gl-px-5 gl-py-4">
          <dt class="gl-w-20 gl-shrink-0 gl-font-normal gl-text-subtle">
            {{ s__('AiGovernance|Connection method') }}
          </dt>
          <dd class="gl-m-0">{{ s__('AiGovernance|GitLab MCP server') }}</dd>
        </div>
      </dl>
    </gl-card>
  </section>
</template>
