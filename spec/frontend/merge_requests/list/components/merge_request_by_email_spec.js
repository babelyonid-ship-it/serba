import { GlModal, GlSprintf, GlFormInputGroup, GlButton } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import MockAdapter from 'axios-mock-adapter';
import axios from '~/lib/utils/axios_utils';
import { extendedWrapper } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import MergeRequestByEmail from '~/merge_requests/list/components/merge_request_by_email.vue';
import SimpleCopyButton from '~/vue_shared/components/simple_copy_button.vue';

jest.mock('~/sentry/sentry_browser_wrapper');

const initialEmail = 'incoming+project-123-token-merge-request@example.com';
const resetPath = '/-/profile/reset_incoming_email_token';

const mockToastShow = jest.fn();

describe('MergeRequestByEmail', () => {
  let wrapper;
  let mockAxios;
  let glModalDirective;

  const { bindInternalEventDocument } = useMockInternalEventsTracking();

  function createComponent(injectedProperties = {}) {
    glModalDirective = jest.fn();

    wrapper = extendedWrapper(
      shallowMount(MergeRequestByEmail, {
        stubs: {
          GlModal,
          GlSprintf,
          GlFormInputGroup,
          GlButton,
          SimpleCopyButton,
        },
        directives: {
          glModal: {
            bind(_, { value }) {
              glModalDirective(value);
            },
          },
        },
        mocks: {
          $toast: {
            show: mockToastShow,
          },
        },
        provide: {
          initialEmail,
          emailsHelpPagePath: '/help/development/emails.md#email-namespace',
          quickActionsHelpPath: '/help/user/project/quick_actions.md',
          markdownHelpPath: '/help/user/markdown.md',
          resetPath,
          ...injectedProperties,
        },
      }),
    );
  }

  beforeEach(() => {
    mockAxios = new MockAdapter(axios);
  });

  afterEach(() => {
    mockAxios.restore();
  });

  const findModalButton = () => wrapper.findByTestId('email-merge-request-link');
  const findFormInputGroup = () => wrapper.findComponent(GlFormInputGroup);
  const findMailtoButton = () =>
    wrapper
      .findAllComponents(GlButton)
      .wrappers.find(
        (btn) => btn.attributes('href') && btn.attributes('href').startsWith('mailto:'),
      );

  const clickResetEmail = async () => {
    await wrapper.findComponentByTestId('reset_email_token_link').trigger('click');

    await waitForPromises();
  };

  describe('modal button', () => {
    it('renders a link with "Email a new merge request to this project"', () => {
      createComponent();
      expect(findModalButton().text()).toBe('Email a new merge request to this project');
    });

    it('binds the modal directive to open the correct modal', () => {
      createComponent();

      expect(glModalDirective).toHaveBeenCalledWith('merge-request-email-modal');
    });

    it('has the internal event tracking attribute', () => {
      createComponent();

      expect(findModalButton().attributes('data-event-tracking')).toBe(
        'click_email_merge_request_project_merge_requests_list_page',
      );
    });

    describe('when clicked', () => {
      let trackEventSpy;

      beforeEach(() => {
        createComponent();

        const internalEvents = bindInternalEventDocument(wrapper.element);
        trackEventSpy = internalEvents.trackEventSpy;
        internalEvents.triggerEvent(findModalButton().element);
      });

      it('tracks the internal event', () => {
        expect(trackEventSpy).toHaveBeenCalledWith(
          'click_email_merge_request_project_merge_requests_list_page',
          {},
        );
      });
    });
  });

  describe('modal', () => {
    it('renders a read-only email input field', () => {
      createComponent();

      expect(findFormInputGroup().props('value')).toBe(initialEmail);
    });

    it('renders a mailto button with url-encoded subject and body', () => {
      createComponent();

      expect(findMailtoButton().attributes('href')).toBe(
        `mailto:${initialEmail}?subject=${encodeURIComponent('Enter the merge request title')}&body=${encodeURIComponent('Enter the merge request description')}`,
      );
    });

    describe('reset email', () => {
      it('should send request to reset email token', async () => {
        mockAxios.onPut(resetPath).reply(200, { new_address: initialEmail });

        createComponent();

        await clickResetEmail();

        expect(mockAxios.history.put).toHaveLength(1);
        expect(mockAxios.history.put[0].url).toBe(resetPath);
      });

      describe('when the request succeeds', () => {
        let newEmail;

        beforeEach(async () => {
          newEmail = 'incoming+project-123-newtoken-merge-request@example.com';
          mockAxios.onPut(resetPath).reply(200, { new_address: newEmail });
          createComponent();
          await clickResetEmail();
        });

        it('should update the email', () => {
          expect(findFormInputGroup().props('value')).toBe(newEmail);
        });
      });

      describe('when the request fails', () => {
        beforeEach(async () => {
          mockAxios.onPut(resetPath).reply(500);
          createComponent();
          await clickResetEmail();
        });

        it('should show a toast message and report to Sentry', () => {
          expect(mockToastShow).toHaveBeenCalledWith(
            'There was an error when resetting email token.',
          );
          expect(Sentry.captureException).toHaveBeenCalled();
          expect(findFormInputGroup().props('value')).toBe(initialEmail);
        });
      });

      describe('when resetPath is not provided', () => {
        beforeEach(async () => {
          createComponent({ resetPath: '' });
          await clickResetEmail();
        });

        it('does not send a request', () => {
          expect(mockAxios.history.put).toHaveLength(0);
        });
      });

      it('does not send a second request while a reset is already in progress', async () => {
        mockAxios.onPut(resetPath).reply(200, { new_address: initialEmail });

        createComponent();

        const resetLink = wrapper.findComponentByTestId('reset_email_token_link');
        await resetLink.trigger('click');
        await resetLink.trigger('click');
        await waitForPromises();

        expect(mockAxios.history.put).toHaveLength(1);
      });
    });
  });
});
