<script>
import { GlIcon, GlLink, GlTableLite } from '@gitlab/ui';
import { s__ } from '~/locale';
import { RESOURCES } from '../constants';

export default {
  name: 'OrganizationAccessResourcesTable',
  components: { GlIcon, GlLink, GlTableLite },
  props: {
    organizationPath: {
      type: String,
      required: true,
    },
  },
  computed: {
    items() {
      return Object.values(RESOURCES).map((resource) => ({
        resource,
        membersPath: resource.membersPath?.(this.organizationPath) || null,
      }));
    },
  },
  fields: [{ key: 'resource', label: s__('OrganizationAccess|Resource') }],
};
</script>

<template>
  <gl-table-lite :items="items" :fields="$options.fields" stacked="md">
    <template #table-caption>
      <span class="gl-sr-only">{{ s__('OrganizationAccess|Organization resources') }}</span>
    </template>

    <template #cell(resource)="{ item }">
      <div class="gl-flex gl-items-center gl-gap-3" data-testid="resource-cell">
        <gl-icon :name="item.resource.icon" variant="subtle" />
        <gl-link
          v-if="item.membersPath"
          :href="item.membersPath"
          class="gl-font-bold"
          data-testid="resource-link"
        >
          {{ item.resource.label }}
        </gl-link>
        <span v-else class="gl-font-bold" data-testid="resource-text">{{
          item.resource.label
        }}</span>
      </div>
    </template>
  </gl-table-lite>
</template>
