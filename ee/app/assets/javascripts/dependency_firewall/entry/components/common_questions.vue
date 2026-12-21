<script>
import { GlIcon, GlLink } from '@gitlab/ui';
import { helpPagePath } from '~/helpers/help_page_helper';
import { s__ } from '~/locale';

const DOCS_PATH = helpPagePath('user/application_security/dependency_firewall/_index');
const ECOSYSTEMS_DOCS_PATH = helpPagePath('user/application_security/dependency_firewall/_index', {
  anchor: 'supported-ecosystems',
});

export default {
  name: 'CommonQuestions',
  components: { GlIcon, GlLink },
  headingId: 'dependency-firewall-common-questions-heading',
  questions: [
    {
      text: s__('DependencyFirewall|How does Dependency Firewall work?'),
      href: DOCS_PATH,
    },
    {
      text: s__('DependencyFirewall|How is Dependency Firewall billed?'),
      href: DOCS_PATH,
    },
    {
      text: s__('DependencyFirewall|What happens when GitLab Credits run out?'),
      href: DOCS_PATH,
    },
    {
      text: s__('DependencyFirewall|Which package managers does it check?'),
      href: ECOSYSTEMS_DOCS_PATH,
    },
  ],
};
</script>

<template>
  <aside
    :aria-labelledby="$options.headingId"
    class="gl-border gl-flex gl-flex-col gl-gap-5 gl-rounded-lg gl-border-subtle gl-bg-subtle gl-p-7"
  >
    <h3
      :id="$options.headingId"
      class="gl-m-0 gl-flex gl-items-center gl-gap-3 gl-text-base gl-font-bold gl-leading-20 gl-text-default"
    >
      <gl-icon name="external-link" variant="subtle" :size="14" />
      {{ s__('DependencyFirewall|Common questions') }}
    </h3>
    <ul
      class="-gl-mt-2 gl-mb-0 gl-flex gl-flex-col gl-gap-2 gl-pl-5 gl-leading-20 marker:gl-text-link"
    >
      <li v-for="question in $options.questions" :key="question.text">
        <gl-link :href="question.href" target="_blank">{{ question.text }}</gl-link>
      </li>
    </ul>
    <p
      class="gl-border-t gl-m-0 gl-border-default gl-pt-5 gl-text-sm gl-leading-20 gl-text-subtle"
      data-testid="common-questions-note"
    >
      <gl-icon name="information-o" variant="subtle" :size="14" class="gl-mr-3" />
      {{
        s__(
          'DependencyFirewall|Dependency Firewall uses GitLab Credits for each unique artifact it checks in a month. Each package version counts once a month, however often builds install it.',
        )
      }}
    </p>
  </aside>
</template>
