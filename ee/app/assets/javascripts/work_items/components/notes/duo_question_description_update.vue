<script>
import { GlLoadingIcon, GlSprintf } from '@gitlab/ui';

export default {
  name: 'DuoQuestionDescriptionUpdate',
  components: {
    GlLoadingIcon,
    GlSprintf,
  },
};
</script>

<template>
  <div class="gl-flex gl-items-center gl-gap-3 gl-py-2 gl-text-sm">
    <gl-loading-icon size="sm" inline aria-hidden="true" />
    <span>
      <gl-sprintf
        :message="
          s__(
            'WorkItemDuoQuestion|%{strongStart}GitLab Duo%{strongEnd} is updating the description…',
          )
        "
      >
        <template #strong="{ content }">
          <strong>{{ content }}</strong>
        </template>
      </gl-sprintf>
    </span>
  </div>
</template>
