<script>
import emptySearchSvgPath from '@gitlab/svgs/dist/illustrations/empty-state/empty-search-md.svg';
import { GlButton, GlEmptyState } from '@gitlab/ui';

export default {
  name: 'ArtifactRegistryArtifactsNoMatchState',
  components: {
    GlButton,
    GlEmptyState,
  },
  emits: ['clear-search'],
  emptySearchSvgPath,
};
</script>

<template>
  <gl-empty-state
    :svg-path="$options.emptySearchSvgPath"
    :title="__('No results found')"
    :description="__('Edit your search and try again.')"
    data-testid="artifacts-no-match-state"
  >
    <template #actions>
      <gl-button data-testid="clear-search" @click="$emit('clear-search')">
        {{ __('Clear search') }}
      </gl-button>
    </template>
  </gl-empty-state>
</template>
