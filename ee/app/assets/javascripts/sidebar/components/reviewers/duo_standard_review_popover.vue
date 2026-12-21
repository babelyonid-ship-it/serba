<script>
import { GlBadge, GlLink, GlPopover } from '@gitlab/ui';
import { STANDARD_REVIEW_HELP_PATH } from './constants';

export default {
  name: 'DuoStandardReviewPopover',
  helpPath: STANDARD_REVIEW_HELP_PATH,
  components: { GlBadge, GlLink, GlPopover },
  props: {
    target: {
      type: Function,
      required: true,
    },
  },
};
</script>

<template>
  <gl-popover
    :target="target"
    placement="left"
    boundary="viewport"
    triggers="hover focus"
    data-testid="duo-standard-review-popover"
  >
    <template #title>
      <div class="gl-flex gl-items-center gl-gap-3">
        {{ s__('DuoCodeReview|Standard review') }}
        <gl-badge variant="neutral">{{ s__('DuoCodeReview|Beta') }}</gl-badge>
      </div>
    </template>
    <p class="gl-mb-3">
      {{
        s__(
          'DuoCodeReview|Choose Standard when you want a thorough review of complex changes, where GitLab Duo explores more of the codebase. Standard reviews take longer and use variable pricing.',
        )
      }}
    </p>
    <gl-link :href="$options.helpPath" target="_blank">{{
      s__('DuoCodeReview|Learn more about review levels')
    }}</gl-link>
  </gl-popover>
</template>
