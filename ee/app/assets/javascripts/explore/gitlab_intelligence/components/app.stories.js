import Vue from 'vue';
import VueRouter from 'vue-router';
import { GlBadge, GlButton, GlCollapsibleListbox } from '@gitlab/ui';
import createMockApollo from 'helpers/mock_apollo_helper';
import '../../../../stylesheets/page_bundles/explore_gitlab_intelligence.scss';
import getGitlabIntelligenceConfigQuery from '../graphql/get_gitlab_intelligence_config.query.graphql';
import GitlabIntelligenceApp from './app.vue';

Vue.use(VueRouter);

// The elements the modern theme's token overrides change, so the overrides can be checked here
// while no page on master has them yet.
const ThemeSample = {
  name: 'ThemeSample',
  components: { GlBadge, GlButton, GlCollapsibleListbox },
  data() {
    return { selected: 'week' };
  },
  items: [
    { value: 'week', text: 'Last 7 days' },
    { value: 'month', text: 'Last 30 days' },
  ],
  template: `
    <div class="gl-flex gl-flex-col gl-gap-5 gl-p-5">
      <div class="gl-flex gl-flex-wrap gl-items-center gl-gap-3">
        <gl-button>Default</gl-button>
        <gl-button variant="confirm">Confirm</gl-button>
        <gl-button disabled>Disabled</gl-button>
        <gl-button icon="settings" aria-label="Settings" />
        <gl-collapsible-listbox v-model="selected" :items="$options.items" />
        <gl-badge>Beta</gl-badge>
      </div>
      <section class="gl-border gl-rounded-lg gl-border-default gl-p-5">
        <h2 class="gl-m-0 gl-text-lg">Panel with a default border</h2>
        <hr class="gl-my-4" />
        <p class="gl-m-0 gl-text-subtle">Dividers and panel borders use the default border color.</p>
      </section>
      <section class="gl-flex gl-items-center gl-gap-3 gl-rounded-lg gl-bg-subtle gl-p-5">
        <span>Default button on a raised surface</span>
        <gl-button>Default</gl-button>
      </section>
      <section class="gl-relative gl-overflow-hidden gl-rounded-lg gl-border gl-border-default gl-p-5">
        <p class="gl-m-0 gl-whitespace-nowrap gl-font-monospace">
          {{ $options.overlapText }}
        </p>
        <gl-button icon="copy-to-clipboard" aria-label="Copy" class="gl-absolute gl-right-5 gl-top-4" />
      </section>
    </div>`,
  overlapText: 'A default button over content hides the text under it. '.repeat(4),
};

const createRouter = () => {
  const router = new VueRouter({
    mode: 'abstract',
    routes: [{ path: '/', component: ThemeSample }],
  });
  router.push('/');
  return router;
};

const configResponse = {
  data: {
    gitlabIntelligenceConfig: {
      __typename: 'GitlabIntelligenceConfig',
      dataSourceClickhouse: false,
    },
  },
};

const createStory =
  (respond = () => Promise.resolve(configResponse)) =>
  ({ analyticsDashboardThemes }, { argTypes }) => {
    window.gon = {
      ...window.gon,
      features: { ...window.gon?.features, analyticsDashboardThemes },
    };

    return {
      components: { GitlabIntelligenceApp },
      props: Object.keys(argTypes),
      apolloProvider: createMockApollo([[getGitlabIntelligenceConfigQuery, respond]]),
      router: createRouter(),
      // The app reads the flag from `window.gon`, which isn't reactive, so a new flag value
      // remounts it instead of updating it in place.
      template: '<gitlab-intelligence-app :key="String(analyticsDashboardThemes)" />',
    };
  };

export default {
  component: GitlabIntelligenceApp,
  title: 'ee/explore/gitlab_intelligence/components/app',
  args: { analyticsDashboardThemes: true },
  argTypes: {
    analyticsDashboardThemes: {
      description: 'The `analytics_dashboard_themes` feature flag, which turns on the modern theme',
      control: 'boolean',
    },
  },
};

// The modern theme only overrides dark mode tokens, so in light mode both themes look the same.
// The dark mode toolbar resets the class on <html> for every story, so the dark mode is scoped:
// `gl-dark-scope` switches the Pajamas tokens and `gl-dark` matches the theme's overrides.
const withDarkMode = () => ({
  template: '<div class="gl-dark gl-dark-scope gl-bg-default gl-text-default"><story /></div>',
});

export const ModernTheme = createStory().bind({});
ModernTheme.decorators = [withDarkMode];

export const ClassicTheme = createStory().bind({});
ClassicTheme.args = { analyticsDashboardThemes: false };
ClassicTheme.decorators = [withDarkMode];

export const Loading = createStory(() => new Promise(() => {})).bind({});

export const LoadError = createStory(() => Promise.reject(new Error('Request failed'))).bind({});
