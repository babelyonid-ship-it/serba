<script>
import { GlIcon } from '@gitlab/ui';
import { TYPENAME_PROJECT } from '~/graphql_shared/constants';
import { __, n__, sprintf } from '~/locale';

export default {
  name: 'ClaudeBoundaryList',
  components: {
    GlIcon,
  },
  props: {
    items: {
      type: Array,
      required: false,
      default: () => [],
    },
  },
  methods: {
    isProject(item) {
      // The same source as the selector the items come from, so both name an item alike.
      // eslint-disable-next-line no-underscore-dangle
      return item.__typename === TYPENAME_PROJECT;
    },
    kind(item) {
      return this.isProject(item) ? __('Project') : __('Group');
    },
    hasCounts({ descendantGroupsCount, projectsCount }) {
      return descendantGroupsCount != null && projectsCount != null;
    },
    subgroupCount({ descendantGroupsCount }) {
      return sprintf(n__('%{count} subgroup', '%{count} subgroups', descendantGroupsCount), {
        count: descendantGroupsCount,
      });
    },
    projectCount({ projectsCount }) {
      return sprintf(n__('%{count} project', '%{count} projects', projectsCount), {
        count: projectsCount,
      });
    },
  },
};
</script>

<template>
  <ul v-if="items.length" class="gl-m-0 gl-flex gl-list-none gl-flex-col gl-gap-3 gl-p-0">
    <li v-for="item in items" :key="item.id" data-testid="claude-boundary-item">
      <div class="gl-flex gl-items-center gl-gap-3">
        <gl-icon
          :name="isProject(item) ? 'project' : 'group'"
          variant="subtle"
          class="gl-shrink-0"
        />
        <span class="gl-sr-only">{{ kind(item) }}</span>
        <span class="gl-wrap-anywhere">{{ item.fullPath }}</span>
      </div>
      <div
        v-if="hasCounts(item)"
        class="gl-ml-6 gl-text-sm gl-text-subtle"
        data-testid="claude-boundary-item-counts"
      >
        {{ subgroupCount(item) }}, {{ projectCount(item) }}
      </div>
    </li>
  </ul>
</template>
