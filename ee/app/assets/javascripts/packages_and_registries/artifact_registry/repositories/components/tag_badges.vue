<script>
import { GlBadge, GlButton, GlPopover, GlTruncate } from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { s__, sprintf } from '~/locale';

const MAX_TAGS_SHOWN = 5;

export default {
  name: 'ArtifactRegistryTagBadges',
  components: {
    GlBadge,
    GlButton,
    GlPopover,
    GlTruncate,
  },
  props: {
    tags: {
      type: Array,
      required: false,
      default: () => [],
    },
  },
  data() {
    return {
      popoverTarget: uniqueId('tag-badges-popover-'),
    };
  },
  computed: {
    visibleTags() {
      return this.tags.slice(0, MAX_TAGS_SHOWN);
    },
    collapsedTags() {
      return this.tags.slice(MAX_TAGS_SHOWN);
    },
    moreTagsText() {
      return sprintf(s__('ArtifactRegistry|+%{count} more'), { count: this.collapsedTags.length });
    },
  },
};
</script>

<template>
  <ul
    v-if="tags.length"
    class="gl-m-0 gl-flex gl-list-none gl-flex-wrap gl-items-center gl-gap-3 gl-p-0"
    :aria-label="s__('ArtifactRegistry|Tags')"
    data-testid="tag-badges"
  >
    <gl-badge
      v-for="tag in visibleTags"
      :key="tag"
      tag="li"
      class="gl-max-w-15"
      variant="info"
      data-testid="tag-badge"
    >
      <gl-truncate :text="tag" position="middle" with-tooltip />
    </gl-badge>

    <li v-if="collapsedTags.length">
      <gl-button
        :id="popoverTarget"
        category="tertiary"
        size="small"
        data-testid="tag-badges-more"
        >{{ moreTagsText }}</gl-button
      >

      <gl-popover :target="popoverTarget" :title="s__('ArtifactRegistry|All tags')">
        <div class="gl-flex gl-flex-wrap gl-gap-3">
          <gl-badge
            v-for="tag in collapsedTags"
            :key="tag"
            class="gl-max-w-15"
            variant="info"
            data-testid="tag-badges-collapsed"
          >
            <gl-truncate :text="tag" position="middle" with-tooltip />
          </gl-badge>
        </div>
      </gl-popover>
    </li>
  </ul>
</template>
