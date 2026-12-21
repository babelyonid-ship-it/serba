<script>
import { GlIcon } from '@gitlab/ui';
import { n__, s__, sprintf } from '~/locale';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import CreateButton from '../components/create_button.vue';
import { formattedCount, humanSizeClamped, toCount } from '../../utils';
import RepositoriesActionsMenu from './repositories_actions_menu.vue';

export default {
  name: 'ArtifactRegistryRepositoriesHeader',
  components: {
    CreateButton,
    GlIcon,
    PageHeading,
    RepositoriesActionsMenu,
  },
  props: {
    permissions: {
      type: Object,
      required: false,
      default: null,
    },
    statistics: {
      type: Object,
      required: false,
      default: null,
    },
  },
  emits: ['open-signing-keys'],
  computed: {
    // Each figure is nullable on its own. An unknown one is left out rather than rendered as
    // zero, which would read as an empty namespace.
    statisticsItems() {
      const { repositoriesCount, deduplicatedSizeBytes } = this.statistics ?? {};
      const items = [];

      if (repositoriesCount != null) {
        items.push({
          testId: 'repositories-count',
          icon: 'infrastructure-registry',
          text: sprintf(
            n__(
              'ArtifactRegistry|%{count} repository',
              'ArtifactRegistry|%{count} repositories',
              toCount(repositoriesCount),
            ),
            { count: formattedCount(repositoriesCount) },
          ),
        });
      }

      if (deduplicatedSizeBytes != null) {
        items.push({
          testId: 'storage-used',
          icon: 'archive',
          label: s__('ArtifactRegistry|Storage used'),
          text: humanSizeClamped(deduplicatedSizeBytes),
        });
      }

      return items;
    },
  },
  methods: {
    // eslint-disable-next-line vue/no-unused-properties -- called from parent component via $refs
    focusToggle() {
      this.$refs.actionsMenu.focusToggle();
    },
  },
};
</script>

<template>
  <page-heading :heading="s__('ArtifactRegistry|Repositories')">
    <template v-if="statisticsItems.length" #description>
      <div class="gl-flex gl-flex-wrap gl-gap-5" data-testid="statistics-summary">
        <span
          v-for="item in statisticsItems"
          :key="item.testId"
          class="gl-flex gl-items-center gl-gap-2 gl-text-default"
          :data-testid="item.testId"
        >
          <gl-icon :name="item.icon" />
          <span v-if="item.label" class="gl-sr-only">{{ item.label }}</span>
          {{ item.text }}
        </span>
      </div>
    </template>
    <template #actions>
      <create-button :permissions="permissions" placement="bottom-end" />
      <repositories-actions-menu
        ref="actionsMenu"
        :permissions="permissions"
        @open-signing-keys="$emit('open-signing-keys')"
      />
    </template>
  </page-heading>
</template>
