<script>
import { GlLink, GlSprintf } from '@gitlab/ui';
import { helpPagePath } from '~/helpers/help_page_helper';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import ResourcesTable from './resources_table.vue';

export default {
  name: 'OrganizationAccessApp',
  components: { GlLink, GlSprintf, PageHeading, ResourcesTable },
  props: {
    organizationPath: {
      type: String,
      required: true,
    },
  },
  helpPath: helpPagePath('user/organization/organization_access'),
};
</script>

<template>
  <div>
    <page-heading :heading="s__('OrganizationAccess|Organization access')">
      <template #description>
        <gl-sprintf
          :message="
            s__(
              'OrganizationAccess|Manage who can use products that belong to the whole organization. Organization administrators and Artifact Admins can make changes. %{linkStart}Learn more%{linkEnd}.',
            )
          "
        >
          <template #link="{ content }">
            <gl-link variant="inline" :href="$options.helpPath">{{ content }}</gl-link>
          </template>
        </gl-sprintf>
      </template>
    </page-heading>
    <resources-table :organization-path="organizationPath" />
  </div>
</template>
