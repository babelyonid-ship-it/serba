<script>
import { GlAlert, GlLink, GlSprintf } from '@gitlab/ui';
import { helpPagePath } from '~/helpers/help_page_helper';

export default {
  name: 'ForgeUpdateAlert',
  components: {
    GlAlert,
    GlLink,
    GlSprintf,
  },
  docsPath: helpPagePath('integration/jira/connect-app', {
    anchor: 'migration-from-atlassian-connect-to-forge',
  }),
};
</script>

<template>
  <gl-alert
    variant="warning"
    :dismissible="false"
    :title="s__('JiraConnect|Upgrade GitLab before the next update of this app')"
  >
    <gl-sprintf
      :message="
        s__(
          'JiraConnect|This app moves to Atlassian Forge in coming updates. You can approve the first update at any time. After it, this app shows a Forge configuration page. Before you approve any later update, please upgrade your GitLab instance to GitLab 19.8 or later, save its URL on that page, and wait until the page shows Ready. If you approve a later update earlier, Jira stops syncing with your instance until you complete these steps. %{linkStart}Learn more%{linkEnd}.',
        )
      "
    >
      <template #link="{ content }">
        <gl-link :href="$options.docsPath" target="_blank">{{ content }}</gl-link>
      </template>
    </gl-sprintf>
  </gl-alert>
</template>
