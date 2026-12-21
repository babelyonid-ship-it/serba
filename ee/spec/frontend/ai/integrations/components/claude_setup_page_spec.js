import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert, GlLoadingIcon } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { visitUrl } from '~/lib/utils/url_utility';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import ClaudeSetupPage from 'ee/ai/integrations/components/claude_setup_page.vue';
import ClaudeAboutCard from 'ee/ai/integrations/components/claude_about_card.vue';
import ClaudeConfigurationForm from 'ee/ai/integrations/components/claude_configuration_form.vue';

jest.mock('~/sentry/sentry_browser_wrapper');
jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  visitUrl: jest.fn(),
}));

Vue.use(VueApollo);

const GROUP_PATH = 'my-group';
const INTEGRATIONS_PATH = '/groups/my-group/-/automate/integrations';
const CLAUDE_PATH = '/groups/my-group/-/automate/integrations/claude';
const ENABLE_ERROR = 'Could not enable Claude. Try again.';

describe('ClaudeSetupPage', () => {
  let wrapper;
  let claudeIntegrationResolver;
  let enableResolver;
  let settleIntegration;
  let settleEnable;

  const createComponent = ({ returnPath = INTEGRATIONS_PATH } = {}) => {
    claudeIntegrationResolver = jest.fn(
      () =>
        new Promise((resolve, reject) => {
          settleIntegration = { resolve, reject };
        }),
    );
    enableResolver = jest.fn(
      () =>
        new Promise((resolve, reject) => {
          settleEnable = { resolve, reject };
        }),
    );
    const { apolloProvider } = createControlledMockApollo([], {
      Query: { claudeIntegration: claudeIntegrationResolver },
      Mutation: { claudeIntegrationEnable: enableResolver },
    });

    wrapper = shallowMountExtended(ClaudeSetupPage, {
      apolloProvider,
      propsData: { groupFullPath: GROUP_PATH, returnPath, claudePath: CLAUDE_PATH },
      stubs: { PageHeading },
    });
  };

  const integration = (attributes) => ({
    __typename: 'ClaudeIntegration',
    id: GROUP_PATH,
    enabled: false,
    boundary: 'ALL',
    ...attributes,
  });

  const resolveIntegration = async (attributes) => {
    settleIntegration.resolve(integration(attributes));
    await waitForPromises();
  };

  const enabledPayload = () => ({
    __typename: 'ClaudeIntegrationEnablePayload',
    claudeIntegration: integration({ enabled: true }),
    errors: [],
  });

  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findLoadError = () => wrapper.findComponent(GlAlert);
  const findAbout = () => wrapper.findComponent(ClaudeAboutCard);
  const findForm = () => wrapper.findComponent(ClaudeConfigurationForm);
  const submitForm = (boundary = 'ALL') => findForm().vm.$emit('submit', { boundary });

  describe('when the Owner came from the integrations page', () => {
    beforeEach(() => {
      createComponent();
    });

    it('asks for the state of the group', () => {
      expect(claudeIntegrationResolver).toHaveBeenCalledTimes(1);
      expect(claudeIntegrationResolver).toHaveBeenCalledWith(
        {},
        { fullPath: GROUP_PATH },
        expect.anything(),
        expect.anything(),
      );
    });

    it('names the page once, beside a decorative logo', () => {
      expect(wrapper.findAll('h1')).toHaveLength(1);
      expect(wrapper.find('h1').text()).toBe('Set up Claude');
      expect(wrapper.find('img').attributes('alt')).toBe('');
    });

    it('says what the Owner chooses here', () => {
      expect(wrapper.findByTestId('page-heading-description').text()).toBe(
        'Choose what Claude can access. Users still approve access themselves on a consent screen.',
      );
    });

    describe('while the state is loading', () => {
      it('shows a loading icon in place of the form', () => {
        expect(findLoadingIcon().exists()).toBe(true);
        expect(findForm().exists()).toBe(false);
        expect(findAbout().exists()).toBe(false);
      });
    });

    describe('when the state cannot be loaded', () => {
      beforeEach(async () => {
        settleIntegration.reject(new Error('Network error'));
        await waitForPromises();
      });

      it('says so with our own text and reports the error once', () => {
        expect(findLoadError().text()).toBe(
          'Could not load the Claude integration. Refresh the page to try again.',
        );
        expect(findLoadError().props('dismissible')).toBe(false);
        expect(wrapper.text()).not.toContain('Network error');
        expect(Sentry.captureException).toHaveBeenCalledTimes(1);
      });

      it('shows no form', () => {
        expect(findForm().exists()).toBe(false);
        expect(findLoadingIcon().exists()).toBe(false);
      });
    });

    describe('when Claude is already enabled', () => {
      beforeEach(async () => {
        await resolveIntegration({ enabled: true });
      });

      it('sends the Owner to the Claude page', () => {
        expect(visitUrl).toHaveBeenCalledTimes(1);
        expect(visitUrl).toHaveBeenCalledWith(CLAUDE_PATH);
      });

      it('keeps the loading icon instead of showing the form', () => {
        expect(findLoadingIcon().exists()).toBe(true);
        expect(findForm().exists()).toBe(false);
      });
    });

    describe('when the group has no Claude integration yet', () => {
      beforeEach(async () => {
        settleIntegration.resolve(null);
        await waitForPromises();
      });

      it('shows the form', () => {
        expect(findForm().exists()).toBe(true);
        expect(visitUrl).not.toHaveBeenCalled();
      });
    });

    describe('when Claude is not enabled', () => {
      beforeEach(async () => {
        await resolveIntegration();
      });

      it('shows what the integration is, above the form', () => {
        expect(findAbout().element.compareDocumentPosition(findForm().element)).toBe(
          Node.DOCUMENT_POSITION_FOLLOWING,
        );
        expect(findLoadingIcon().exists()).toBe(false);
        expect(findLoadError().exists()).toBe(false);
      });

      it('offers to enable Claude or to return', () => {
        expect(findForm().props()).toMatchObject({
          submitText: 'Enable Claude',
          cancelPath: INTEGRATIONS_PATH,
          isSubmitting: false,
          errorMessage: '',
        });
      });

      it('does not leave the page', () => {
        expect(visitUrl).not.toHaveBeenCalled();
      });

      describe('when the form is submitted', () => {
        beforeEach(async () => {
          submitForm('ALL');
          await waitForPromises();
        });

        it('enables Claude for the group with the chosen boundary', () => {
          expect(enableResolver).toHaveBeenCalledTimes(1);
          expect(enableResolver).toHaveBeenCalledWith(
            {},
            { groupPath: GROUP_PATH, boundary: 'ALL' },
            expect.anything(),
            expect.anything(),
          );
        });

        it('shows the form as submitting', () => {
          expect(findForm().props('isSubmitting')).toBe(true);
        });

        it('ignores a second submit', async () => {
          submitForm('ALL');
          await waitForPromises();

          expect(enableResolver).toHaveBeenCalledTimes(1);
        });

        describe('and Claude is enabled', () => {
          beforeEach(async () => {
            settleEnable.resolve(enabledPayload());
            await waitForPromises();
          });

          it('returns to the page the Owner came from, and nowhere else', () => {
            expect(visitUrl).toHaveBeenCalledTimes(1);
            expect(visitUrl).toHaveBeenCalledWith(INTEGRATIONS_PATH);
          });

          it('keeps the form submitting until the page changes', () => {
            expect(findForm().props()).toMatchObject({ isSubmitting: true, errorMessage: '' });
            expect(findLoadingIcon().exists()).toBe(false);
          });

          it('reports nothing', () => {
            expect(Sentry.captureException).not.toHaveBeenCalled();
          });
        });

        describe.each([
          [
            'the answer has errors',
            () => ({
              ...enabledPayload(),
              claudeIntegration: null,
              errors: ['boundary_not_included'],
            }),
          ],
          ['the answer is empty', () => null],
        ])('and %s', (_, payload) => {
          beforeEach(async () => {
            settleEnable.resolve(payload());
            await waitForPromises();
          });

          it('stays on the page with our own text', () => {
            expect(visitUrl).not.toHaveBeenCalled();
            expect(findForm().props('errorMessage')).toBe(ENABLE_ERROR);
            expect(wrapper.text()).not.toContain('boundary_not_included');
          });

          it('lets the Owner try again', () => {
            expect(findForm().props('isSubmitting')).toBe(false);
          });

          it('reports nothing, because the answer is an expected one', () => {
            expect(Sentry.captureException).not.toHaveBeenCalled();
          });

          describe('and the Owner tries again', () => {
            beforeEach(async () => {
              submitForm('ALL');
              await waitForPromises();
            });

            it('clears the error while the second attempt runs', () => {
              expect(enableResolver).toHaveBeenCalledTimes(2);
              expect(findForm().props()).toMatchObject({ isSubmitting: true, errorMessage: '' });
            });

            describe('and the second attempt succeeds', () => {
              beforeEach(async () => {
                settleEnable.resolve(enabledPayload());
                await waitForPromises();
              });

              it('leaves the page', () => {
                expect(visitUrl).toHaveBeenCalledWith(INTEGRATIONS_PATH);
              });
            });

            describe('and the second attempt fails', () => {
              beforeEach(async () => {
                settleEnable.resolve(null);
                await waitForPromises();
              });

              it('shows the error again', () => {
                expect(findForm().props('errorMessage')).toBe(ENABLE_ERROR);
              });
            });
          });
        });

        describe('and the request fails', () => {
          beforeEach(async () => {
            settleEnable.reject(new Error('storage blocked'));
            await waitForPromises();
          });

          it('stays on the page with our own text and reports the error once', () => {
            expect(visitUrl).not.toHaveBeenCalled();
            expect(findForm().props()).toMatchObject({
              isSubmitting: false,
              errorMessage: ENABLE_ERROR,
            });
            expect(wrapper.text()).not.toContain('storage blocked');
            expect(Sentry.captureException).toHaveBeenCalledTimes(1);
          });
        });
      });
    });
  });

  describe('when the Owner came from the Claude page', () => {
    beforeEach(() => {
      createComponent({ returnPath: CLAUDE_PATH });
    });

    describe('and Claude is not enabled', () => {
      beforeEach(async () => {
        await resolveIntegration();
      });

      it('cancels to the Claude page', () => {
        expect(findForm().props('cancelPath')).toBe(CLAUDE_PATH);
      });

      it('returns to the Claude page after enabling', async () => {
        submitForm('ALL');
        await waitForPromises();
        settleEnable.resolve(enabledPayload());
        await waitForPromises();

        expect(visitUrl).toHaveBeenCalledTimes(1);
        expect(visitUrl).toHaveBeenCalledWith(CLAUDE_PATH);
      });
    });
  });
});
