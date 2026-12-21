import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert, GlLoadingIcon } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import GitlabIntelligenceApp from 'ee/explore/gitlab_intelligence/components/app.vue';
import GitlabIntelligenceConfigProvider from 'ee/explore/gitlab_intelligence/components/config_provider.vue';
import getGitlabIntelligenceConfigQuery from 'ee/explore/gitlab_intelligence/graphql/get_gitlab_intelligence_config.query.graphql';

Vue.use(VueApollo);

describe('GitlabIntelligenceApp', () => {
  let wrapper;

  const config = { dataSourceClickhouse: true };

  const createComponent = (handler, { analyticsDashboardThemes = false } = {}) => {
    window.gon.features = { analyticsDashboardThemes };

    wrapper = shallowMountExtended(GitlabIntelligenceApp, {
      apolloProvider: createMockApollo([[getGitlabIntelligenceConfigQuery, handler]]),
      stubs: {
        GitlabIntelligenceConfigProvider: {
          template: '<div><slot></slot></div>',
          props: ['config'],
        },
        RouterView: { template: '<div data-testid="page"></div>' },
      },
    });
  };

  const findPage = () => wrapper.findByTestId('page');
  const findProvider = () => wrapper.findComponent(GitlabIntelligenceConfigProvider);

  it('shows a loading icon while the config loads', () => {
    createComponent(jest.fn(() => new Promise(() => {})));

    expect(wrapper.findComponent(GlLoadingIcon).exists()).toBe(true);
    expect(findPage().exists()).toBe(false);
  });

  it('renders the current page with the config it loaded', async () => {
    createComponent(
      jest.fn().mockResolvedValue({
        data: { gitlabIntelligenceConfig: { __typename: 'GitlabIntelligenceConfig', ...config } },
      }),
    );
    await waitForPromises();

    expect(findProvider().props('config')).toMatchObject(config);
    expect(findPage().exists()).toBe(true);
  });

  describe.each([
    ['the request fails', jest.fn().mockRejectedValue(new Error('Network error'))],
    [
      'the server returns no config',
      jest.fn().mockResolvedValue({ data: { gitlabIntelligenceConfig: null } }),
    ],
  ])('when %s', (_, handler) => {
    beforeEach(async () => {
      createComponent(handler);
      await waitForPromises();
    });

    it('shows an error', () => {
      expect(wrapper.findComponent(GlAlert).text()).toBe(
        'GitLab Intelligence could not load. Refresh the page.',
      );
      expect(findPage().exists()).toBe(false);
    });
  });

  it('reports a failed request to Sentry', async () => {
    jest.spyOn(Sentry, 'captureException');
    createComponent(jest.fn().mockRejectedValue(new Error('Network error')));
    await waitForPromises();

    expect(Sentry.captureException).toHaveBeenCalled();
  });

  describe.each`
    analyticsDashboardThemes | hasModernTheme
    ${true}                  | ${true}
    ${false}                 | ${false}
  `(
    'when analyticsDashboardThemes is $analyticsDashboardThemes',
    ({ analyticsDashboardThemes, hasModernTheme }) => {
      beforeEach(() => {
        createComponent(
          jest.fn(() => new Promise(() => {})),
          { analyticsDashboardThemes },
        );
      });

      it('scopes its styles with the gitlab-intelligence class', () => {
        expect(wrapper.classes()).toContain('gitlab-intelligence');
      });

      it(`sets the modern theme: ${hasModernTheme}`, () => {
        expect(wrapper.classes('gitlab-intelligence-modern')).toBe(hasModernTheme);
      });
    },
  );
});
