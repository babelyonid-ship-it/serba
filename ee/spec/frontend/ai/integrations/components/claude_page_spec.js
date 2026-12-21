import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert, GlBadge, GlButton, GlDisclosureDropdown, GlLoadingIcon, GlTab } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import ClaudePage from 'ee/ai/integrations/components/claude_page.vue';
import ClaudeConfiguration from 'ee/ai/integrations/components/claude_configuration.vue';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

const GROUP_PATH = 'my-group';
const SETUP_PATH = '/groups/my-group/-/automate/integrations/claude/setup';
const EDIT_PATH = '/groups/my-group/-/automate/integrations/claude/edit';

describe('ClaudePage', () => {
  let wrapper;
  let claudeIntegrationResolver;
  let settleIntegration;

  const createComponent = ({ canManage = true } = {}) => {
    claudeIntegrationResolver = jest.fn(
      () =>
        new Promise((resolve, reject) => {
          settleIntegration = { resolve, reject };
        }),
    );
    const { apolloProvider } = createControlledMockApollo([], {
      Query: { claudeIntegration: claudeIntegrationResolver },
    });

    wrapper = shallowMountExtended(ClaudePage, {
      apolloProvider,
      propsData: {
        groupFullPath: GROUP_PATH,
        canManage,
        setupPath: SETUP_PATH,
        editPath: EDIT_PATH,
      },
      stubs: {
        PageHeading,
        GlTabs: stubComponent({}, { template: '<div><slot></slot></div>' }),
        GlTab: stubComponent(GlTab, { template: '<div><slot></slot></div>' }),
      },
    });
  };

  const resolveIntegration = async (integration) => {
    settleIntegration.resolve({
      __typename: 'ClaudeIntegration',
      id: GROUP_PATH,
      boundary: 'ALL',
      ...integration,
    });
    await waitForPromises();
  };

  const findBadge = () => wrapper.findComponent(GlBadge);
  const findEnableButton = () => wrapper.findComponent(GlButton);
  const findActions = () => wrapper.findComponent(GlDisclosureDropdown);
  const findHeadingActions = () => wrapper.findByTestId('page-heading-actions');
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findLoadError = () => wrapper.findComponent(GlAlert);
  const findConfiguration = () => wrapper.findComponent(ClaudeConfiguration);
  const findTabs = () => wrapper.findAllComponents(GlTab);

  beforeEach(() => {
    createComponent();
  });

  it('asks for the state of the group', () => {
    expect(claudeIntegrationResolver).toHaveBeenCalledWith(
      {},
      { fullPath: GROUP_PATH },
      expect.anything(),
      expect.anything(),
    );
  });

  it('names the page once, beside a decorative logo', () => {
    expect(wrapper.findAll('h1')).toHaveLength(1);
    expect(wrapper.find('h1').text()).toBe('Claude');
    expect(wrapper.find('img').attributes('alt')).toBe('');
  });

  it('describes what the page is for', () => {
    expect(wrapper.findByTestId('page-heading-description').text()).toBe(
      'Review how Claude is set up and who is using it.',
    );
  });

  it('has a tab for the configuration and one for member access, without a count', () => {
    expect(
      findTabs().wrappers.map((tab) => [tab.props('title'), tab.props('queryParamValue')]),
    ).toEqual([
      ['Configuration', 'configuration'],
      ['Member access', 'connected-users'],
    ]);
    expect(findTabs().at(1).props('tabCount')).toBeNull();
  });

  describe('while the state is loading', () => {
    it('shows a loading icon in place of the configuration', () => {
      expect(findLoadingIcon().exists()).toBe(true);
      expect(findConfiguration().exists()).toBe(false);
    });

    it('shows no state and no way to act', () => {
      expect(findBadge().exists()).toBe(false);
      expect(findHeadingActions().exists()).toBe(false);
    });
  });

  describe('when Claude is enabled', () => {
    beforeEach(async () => {
      await resolveIntegration({ enabled: true, boundary: 'DENY' });
    });

    it('shows it as active', () => {
      expect(findBadge().text()).toBe('Active');
      expect(findBadge().props()).toMatchObject({ variant: 'success', icon: 'check-circle' });
    });

    it('links only to the configuration form from a named menu', () => {
      expect(findActions().props('toggleText')).toBe('More options for Claude');
      expect(findActions().props('items')).toEqual([
        { text: 'Edit configuration', href: EDIT_PATH },
      ]);
    });

    it('does not offer to enable it again', () => {
      expect(findEnableButton().exists()).toBe(false);
    });

    it('passes the state and the boundary to the configuration', () => {
      expect(findConfiguration().props()).toEqual({ enabled: true, boundary: 'DENY' });
      expect(findLoadingIcon().exists()).toBe(false);
    });
  });

  describe('when Claude is not enabled', () => {
    beforeEach(async () => {
      await resolveIntegration({ enabled: false });
    });

    it('shows it as inactive', () => {
      expect(findBadge().text()).toBe('Inactive');
      expect(findBadge().props()).toMatchObject({ variant: 'neutral', icon: null });
    });

    it('offers to enable it on the setup page, without a menu', () => {
      expect(findEnableButton().text()).toBe('Enable');
      expect(findEnableButton().attributes('href')).toBe(SETUP_PATH);
      expect(findActions().exists()).toBe(false);
    });

    it('tells the configuration that Claude is not enabled', () => {
      expect(findConfiguration().props('enabled')).toBe(false);
    });
  });

  describe('when the group has no Claude integration yet', () => {
    beforeEach(async () => {
      settleIntegration.resolve(null);
      await waitForPromises();
    });

    it('shows no badge and offers to enable it', () => {
      expect(findBadge().exists()).toBe(false);
      expect(findEnableButton().attributes('href')).toBe(SETUP_PATH);
      expect(findActions().exists()).toBe(false);
    });

    it('shows the configuration as not enabled, without a boundary', () => {
      expect(findConfiguration().props()).toEqual({ enabled: false, boundary: null });
    });
  });

  describe('when the boundary is not known', () => {
    beforeEach(async () => {
      await resolveIntegration({ enabled: true, boundary: null });
    });

    it('passes no boundary to the configuration', () => {
      expect(findConfiguration().props('boundary')).toBeNull();
    });
  });

  describe('when the state cannot be loaded', () => {
    beforeEach(async () => {
      settleIntegration.reject(new Error('Network error'));
      await waitForPromises();
    });

    it('says so above the tabs, so that it shows on either tab', () => {
      expect(findLoadError().element.compareDocumentPosition(findTabs().at(0).element)).toBe(
        Node.DOCUMENT_POSITION_FOLLOWING,
      );
    });

    it('says so with our own text and reports the error once', () => {
      expect(findLoadError().text()).toBe(
        'Could not load the Claude integration. Refresh the page to try again.',
      );
      expect(findLoadError().props('dismissible')).toBe(false);
      expect(wrapper.text()).not.toContain('Network error');
      expect(Sentry.captureException).toHaveBeenCalledTimes(1);
    });

    it('shows no state, no configuration and no way to act', () => {
      expect(findBadge().exists()).toBe(false);
      expect(findConfiguration().exists()).toBe(false);
      expect(findHeadingActions().exists()).toBe(false);
    });

    it('keeps both tabs', () => {
      expect(findTabs()).toHaveLength(2);
    });
  });

  describe('when the user cannot manage Claude', () => {
    beforeEach(() => {
      createComponent({ canManage: false });
    });

    describe('and Claude is enabled', () => {
      beforeEach(async () => {
        await resolveIntegration({ enabled: true });
      });

      it('shows the state and the configuration, with no way to act', () => {
        expect(findBadge().text()).toBe('Active');
        expect(findConfiguration().props('enabled')).toBe(true);
        expect(findHeadingActions().exists()).toBe(false);
      });
    });

    describe('and Claude is not enabled', () => {
      beforeEach(async () => {
        await resolveIntegration({ enabled: false });
      });

      it('shows the state, with no way to enable it', () => {
        expect(findBadge().text()).toBe('Inactive');
        expect(findHeadingActions().exists()).toBe(false);
      });
    });
  });
});
