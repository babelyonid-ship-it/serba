<script>
import { GlLoadingIcon } from '@gitlab/ui';
import { parseDocument } from 'yaml';
import { captureException } from '~/sentry/sentry_browser_wrapper';
import PipelineWizard from '~/pipeline_wizard/pipeline_wizard.vue';
import PagesWizardTemplate from '~/pipeline_wizard/templates/pages.yml?raw';
import { logError } from '~/lib/logger';
import { s__ } from '~/locale';
import { visitUrl } from '~/lib/utils/url_utility';
import pagesMarkOnboardingComplete from '../queries/mark_onboarding_complete.graphql';

export const i18n = {
  loadingMessage: s__('GitLabPages|Updating your Pages configuration…'),
};

// gettext cannot read the YAML template, so its user-facing text is translated here.
// Each entry is the path of a text in the template and its translation.
export const templateTranslations = [
  [['title'], s__('GitLabPages|Get started with GitLab Pages')],
  [
    ['description'],
    s__(
      'GitLabPages|Use GitLab Pages to deploy your static website. Follow these steps to create the configuration file, .gitlab-ci.yml, and start a pipeline to deploy the site.',
    ),
  ],
  [['steps', 0, 'inputs', 0, 'label'], s__('GitLabPages|Build image')],
  [
    ['steps', 0, 'inputs', 0, 'description'],
    s__('GitLabPages|A Docker image, used to create an instance where your job runs.'),
  ],
  [['steps', 0, 'inputs', 0, 'invalid-feedback'], s__('GitLabPages|Enter a valid Docker image')],
  [['steps', 0, 'inputs', 1, 'label'], s__('GitLabPages|Choose a directory to publish')],
  [
    ['steps', 0, 'inputs', 1, 'description'],
    s__('GitLabPages|Enter a project directory to publish. The default is "public".'),
  ],
  [['steps', 1, 'inputs', 0, 'label'], s__('GitLabPages|Installation steps')],
  [
    ['steps', 1, 'inputs', 0, 'description'],
    s__(
      'GitLabPages|Enter steps to set up a local build environment, like installing dependencies.',
    ),
  ],
  [['steps', 2, 'inputs', 0, 'label'], s__('GitLabPages|Build steps')],
  [
    ['steps', 2, 'inputs', 0, 'description'],
    s__('GitLabPages|Enter steps to build a production version of your application.'),
  ],
];

export const translateTemplate = (template, translations) => {
  const doc = parseDocument(template);
  translations.forEach(([path, text]) => doc.setIn(path, text));
  return doc.toString();
};

export default {
  name: 'PagesPipelineWizard',
  i18n,
  PagesWizardTemplate: translateTemplate(PagesWizardTemplate, templateTranslations),
  components: {
    PipelineWizard,
    GlLoadingIcon,
  },
  props: {
    projectPath: {
      type: String,
      required: true,
    },
    defaultBranch: {
      type: String,
      required: true,
    },
    redirectToWhenDone: {
      type: String,
      required: true,
    },
  },
  data() {
    return {
      loading: false,
    };
  },
  methods: {
    async updateOnboardingState() {
      try {
        await this.$apollo.mutate({
          mutation: pagesMarkOnboardingComplete,
          variables: {
            input: { projectPath: this.projectPath },
          },
        });
      } catch (e) {
        // eslint-disable-next-line @gitlab/require-i18n-strings
        logError('Updating the pages onboarding state failed', e);
        captureException(e);
      }
    },
    async onDone() {
      this.loading = true;
      await this.updateOnboardingState();
      visitUrl(this.redirectToWhenDone);
    },
  },
};
</script>

<template>
  <div>
    <div
      v-if="loading"
      class="gl-rounded-base gl-p-3 gl-text-center"
      data-testid="onboarding-mutation-loading"
    >
      <gl-loading-icon />
      {{ $options.i18n.loadingMessage }}
    </div>
    <pipeline-wizard
      v-else
      :template="$options.PagesWizardTemplate"
      :project-path="projectPath"
      :default-branch="defaultBranch"
      @done="onDone"
    />
  </div>
</template>
