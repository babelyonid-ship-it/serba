import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert, GlBadge, GlButton, GlDisclosureDropdown, GlLoadingIcon } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import ClaudeCard from 'ee/ai/integrations/components/claude_card.vue';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

const GROUP_PATH = 'my-group';
const SETUP_PATH = '/groups/my-group/-/automate/integrations/claude/setup';
const EDIT_PATH = '/groups/my-group/-/automate/integrations/claude/edit';
const USERS_PATH = '/groups/my-group/-/automate/integrations/claude?tab=connected-users';

describe('ClaudeCard', () => {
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

    wrapper = shallowMountExtended(ClaudeCard, {
      apolloProvider,
      propsData: {
        groupFullPath: GROUP_PATH,
        canManage,
        setupPath: SETUP_PATH,
        editPath: EDIT_PATH,
        usersPath: USERS_PATH,
      },
    });
  };

  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findBadge = () => wrapper.findComponent(GlBadge);
  const findEnableButton = () => wrapper.findComponent(GlButton);
  const findActions = () => wrapper.findComponent(GlDisclosureDropdown);
  const findLoadError = () => wrapper.findComponent(GlAlert);

  beforeEach(() => {
    createComponent();
  });

  it('names the integration and its provider', () => {
    expect(wrapper.findByRole('heading', { level: 2 }).text()).toBe('Claude');
    expect(wrapper.text()).toContain('Anthropic');
  });

  const resolveIntegration = async (enabled) => {
    settleIntegration.resolve({
      __typename: 'ClaudeIntegration',
      id: GROUP_PATH,
      enabled,
      boundary: 'ALL',
    });
    await waitForPromises();
  };

  it('asks for the state of the group', () => {
    expect(claudeIntegrationResolver).toHaveBeenCalledWith(
      {},
      { fullPath: GROUP_PATH },
      expect.anything(),
      expect.anything(),
    );
  });

  describe('while the state is loading', () => {
    it('shows a loading icon and no way to act', () => {
      expect(findLoadingIcon().exists()).toBe(true);
      expect(findEnableButton().exists()).toBe(false);
      expect(findActions().exists()).toBe(false);
      expect(findBadge().exists()).toBe(false);
    });
  });

  describe('when Claude is not enabled', () => {
    beforeEach(async () => {
      await resolveIntegration(false);
    });

    it('offers to enable it on the setup page', () => {
      expect(findEnableButton().text()).toBe('Enable');
      expect(findEnableButton().attributes('href')).toBe(SETUP_PATH);
    });

    it('shows it as inactive', () => {
      expect(findBadge().text()).toBe('Inactive');
      expect(findBadge().props()).toMatchObject({ variant: 'neutral', icon: null });
    });

    it('shows no menu or loading icon', () => {
      expect(findActions().exists()).toBe(false);
      expect(findLoadingIcon().exists()).toBe(false);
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
    });
  });

  describe('when Claude is enabled', () => {
    beforeEach(async () => {
      await resolveIntegration(true);
    });

    it('shows it as active', () => {
      expect(findBadge().text()).toBe('Active');
      expect(findBadge().props()).toMatchObject({ variant: 'success', icon: 'check-circle' });
    });

    it('links to the configuration and member access from a named menu', () => {
      expect(findActions().props('toggleText')).toBe('More options for Claude');
      expect(findActions().props('items')).toEqual([
        { text: 'Edit configuration', href: EDIT_PATH },
        { text: 'Manage member access', href: USERS_PATH },
      ]);
    });

    it('does not offer to enable it again', () => {
      expect(findEnableButton().exists()).toBe(false);
    });
  });

  describe('when the state cannot be loaded', () => {
    const error = new Error('Network error');

    beforeEach(async () => {
      settleIntegration.reject(error);
      await waitForPromises();
    });

    it('says so and reports the error once', () => {
      expect(findLoadError().text()).toBe(
        'Could not load the Claude integration. Refresh the page to try again.',
      );
      expect(findLoadError().props('dismissible')).toBe(false);
      expect(Sentry.captureException).toHaveBeenCalledTimes(1);
    });

    it('shows no state and no way to act', () => {
      expect(findBadge().exists()).toBe(false);
      expect(findEnableButton().exists()).toBe(false);
      expect(findActions().exists()).toBe(false);
    });
  });

  describe('when the user cannot manage Claude', () => {
    beforeEach(() => {
      createComponent({ canManage: false });
    });

    describe('and Claude is not enabled', () => {
      beforeEach(async () => {
        await resolveIntegration(false);
      });

      it('shows it as inactive, with no way to enable it', () => {
        expect(findBadge().text()).toBe('Inactive');
        expect(findEnableButton().exists()).toBe(false);
        expect(findActions().exists()).toBe(false);
      });
    });

    describe('and Claude is enabled', () => {
      beforeEach(async () => {
        await resolveIntegration(true);
      });

      it('shows it as active', () => {
        expect(findBadge().text()).toBe('Active');
        expect(findEnableButton().exists()).toBe(false);
      });

      it('links only to member access from the menu', () => {
        expect(findActions().props('items')).toEqual([
          { text: 'Manage member access', href: USERS_PATH },
        ]);
      });
    });
  });
});
