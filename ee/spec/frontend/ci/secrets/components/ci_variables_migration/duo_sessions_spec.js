import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import Visibility from 'visibilityjs';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { createAlert } from '~/alert';
import DuoSessions from 'ee/ci/secrets/components/ci_variables_migration/duo_sessions.vue';
import { ENTITY_PROJECT } from 'ee/ci/secrets/constants';
import { SECRETS_MANAGER_CONTEXT_CONFIG } from 'ee/ci/secrets/context_config';
import getDuoSessionsQuery from 'ee/ci/secrets/graphql/queries/get_ci_variables_secrets_migration_duo_sessions.query.graphql';
import retryDuoSessionMutation from 'ee/ci/secrets/graphql/mutations/retry_ci_variables_secrets_migration_duo_session.mutation.graphql';
import { mockRun, mockRunId } from './mock_data';

jest.mock('visibilityjs');
jest.mock('~/alert');

Vue.use(VueApollo);

describe('DuoSessions', () => {
  let wrapper;
  let apollo;
  let sessionsHandler;
  let retryHandler;

  const session = (overrides) => ({
    __typename: 'CiVariablesSecretsMigrationDuoSession',
    id: 'session-1',
    workflowId: 'gid://gitlab/Ai::DuoWorkflows::Workflow/100',
    status: 'FINISHED',
    error: null,
    errorReason: null,
    secretNames: ['SIGNING_CERT', 'SENDGRID_KEY'],
    mergeRequest: {
      __typename: 'MergeRequest',
      id: 'gid://gitlab/MergeRequest/1',
      iid: '27',
      webPath: '/mr/27',
    },
    ...overrides,
  });

  const sessionsResponse = (duoSessions) => ({
    data: {
      secretsManager: {
        __typename: 'ProjectSecretsManager',
        ciVariablesSecretsMigrationRun: {
          __typename: 'CiVariablesSecretsMigrationRun',
          id: mockRunId,
          duoSessions,
        },
      },
    },
  });

  const createComponent = async (props = {}) => {
    apollo = createControlledMockApollo([
      [getDuoSessionsQuery, sessionsHandler],
      [retryDuoSessionMutation, retryHandler],
    ]);
    wrapper = mountExtended(DuoSessions, {
      apolloProvider: apollo.apolloProvider,
      provide: {
        contextConfig: SECRETS_MANAGER_CONTEXT_CONFIG[ENTITY_PROJECT],
        fullPath: 'group/payments-gateway',
      },
      propsData: {
        run: mockRun({ state: 'FINISHED', failedCount: 1 }),
        canCreateSecret: true,
        ...props,
      },
    });
    await apollo.resolveQuery(getDuoSessionsQuery);
  };

  const findSessions = () => wrapper.findAllByTestId('duo-session');

  beforeEach(() => {
    retryHandler = jest.fn().mockResolvedValue({
      data: {
        ciVariablesSecretsMigrationRetryDuoSession: {
          __typename: 'CiVariablesSecretsMigrationRetryDuoSessionPayload',
          duoSession: null,
          errors: [],
          reason: null,
        },
      },
    });
  });

  describe('with a completed and a failed session', () => {
    beforeEach(async () => {
      sessionsHandler = jest.fn().mockResolvedValue(
        sessionsResponse([
          session(),
          session({
            id: 'session-2',
            workflowId: 'gid://gitlab/Ai::DuoWorkflows::Workflow/101',
            status: 'FAILED',
            secretNames: ['DEPLOY_PASSWORD'],
            mergeRequest: null,
          }),
        ]),
      );
      await createComponent();
    });

    it('lists each session with its status, and the merge request of a completed one', () => {
      expect(wrapper.findByTestId('duo-sessions-summary').text()).toBe(
        '1 session failed and 1 session completed',
      );
      expect(findSessions().at(0).text()).toContain(
        'Update CI/CD jobs to use secrets in payments-gateway (#100)',
      );
      expect(wrapper.findByTestId('duo-merge-request-link').attributes('href')).toBe('/mr/27');
      expect(findSessions().at(1).text()).toContain('Failed');
    });

    it('starts a failed session again and reloads the sessions', async () => {
      await wrapper.findByTestId('duo-try-again').trigger('click');
      await apollo.resolveMutation(retryDuoSessionMutation);

      expect(retryHandler).toHaveBeenCalledWith({
        fullPath: 'group/payments-gateway',
        sessionId: 'session-2',
      });
      expect(sessionsHandler).toHaveBeenCalledTimes(2);
    });

    it('keeps Try again loading, and ignores another click, until the sessions reload', async () => {
      const findTryAgain = () => wrapper.findComponentByTestId('duo-try-again');

      await findTryAgain().trigger('click');
      await findTryAgain().trigger('click');

      expect(findTryAgain().props('loading')).toBe(true);

      await apollo.resolveMutation(retryDuoSessionMutation);

      expect(retryHandler).toHaveBeenCalledTimes(1);
      expect(findTryAgain().props('loading')).toBe(true);

      await apollo.resolveQuery(getDuoSessionsQuery);

      expect(findTryAgain().props('loading')).toBe(false);
    });

    describe('when the session does not start again', () => {
      const dismiss = jest.fn();

      beforeEach(async () => {
        createAlert.mockReturnValue({ dismiss });
        retryHandler.mockResolvedValue({
          data: {
            ciVariablesSecretsMigrationRetryDuoSession: {
              __typename: 'CiVariablesSecretsMigrationRetryDuoSessionPayload',
              duoSession: null,
              errors: ['Only a session that did not start or failed can start again.'],
              reason: null,
            },
          },
        });
        await wrapper.findByTestId('duo-try-again').trigger('click');
        await apollo.resolveMutation(retryDuoSessionMutation);
      });

      it('asks to reload', () => {
        expect(createAlert).toHaveBeenCalledWith({
          message:
            "This GitLab Duo session can't start again right now. Reload the page to see its status.",
        });
      });

      describe('when it unmounts', () => {
        it('dismisses the alert', () => {
          expect(dismiss).not.toHaveBeenCalled();

          wrapper.destroy();

          expect(dismiss).toHaveBeenCalledTimes(1);
        });
      });

      describe('when the session starts once more', () => {
        beforeEach(async () => {
          await apollo.resolveQuery(getDuoSessionsQuery);
          await wrapper.findByTestId('duo-try-again').trigger('click');
        });

        it('dismisses the alert', () => {
          expect(dismiss).toHaveBeenCalledTimes(1);
        });
      });
    });

    describe('when the session starts again and fails', () => {
      it('says that the start failed', async () => {
        retryHandler.mockResolvedValue({
          data: {
            ciVariablesSecretsMigrationRetryDuoSession: {
              __typename: 'CiVariablesSecretsMigrationRetryDuoSessionPayload',
              duoSession: {
                __typename: 'CiVariablesSecretsMigrationDuoSession',
                id: 'session-2',
              },
              errors: ['Could not obtain Duo Workflow token'],
              reason: null,
            },
          },
        });
        await wrapper.findByTestId('duo-try-again').trigger('click');
        await apollo.resolveMutation(retryDuoSessionMutation);

        expect(createAlert).toHaveBeenCalledWith({
          message: "GitLab Duo couldn't start again.",
        });
      });
    });

    describe('when the entitlement blocks the write', () => {
      it('names the subscription', async () => {
        retryHandler.mockResolvedValue({
          data: {
            ciVariablesSecretsMigrationRetryDuoSession: {
              __typename: 'CiVariablesSecretsMigrationRetryDuoSessionPayload',
              duoSession: null,
              errors: ['Secrets Manager access is restricted for this namespace.'],
              reason: 'TRIAL_EXPIRED',
            },
          },
        });
        await wrapper.findByTestId('duo-try-again').trigger('click');
        await apollo.resolveMutation(retryDuoSessionMutation);

        expect(createAlert).toHaveBeenCalledWith({
          message:
            "Your subscription doesn't allow creating secrets in GitLab Secrets Manager. Contact your subscription owner or billing administrator.",
        });
      });
    });
  });

  describe.each(['FINISHED', 'IDLE'])(
    'when a session ends as %s without a merge request',
    (status) => {
      beforeEach(async () => {
        sessionsHandler = jest
          .fn()
          .mockResolvedValue(sessionsResponse([session({ status, mergeRequest: null })]));
        await createComponent();
      });

      it('shows it as failed, with Try again', () => {
        expect(wrapper.findByTestId('duo-sessions-summary').text()).toBe('1 session failed');
        expect(wrapper.findByTestId('duo-try-again').exists()).toBe(true);
      });
    },
  );

  it('shows an idle session with a merge request as completed, and stops checking the sessions', async () => {
    jest.useFakeTimers();
    sessionsHandler = jest.fn().mockResolvedValue(sessionsResponse([session({ status: 'IDLE' })]));
    await createComponent();
    jest.advanceTimersByTime(60000);

    expect(wrapper.findByTestId('duo-sessions-summary').text()).toBe('1 session completed');
    expect(sessionsHandler).toHaveBeenCalledTimes(1);
  });

  it.each([false, undefined])(
    'hides Try again from a user who cannot create secrets (%s)',
    async (canCreateSecret) => {
      sessionsHandler = jest
        .fn()
        .mockResolvedValue(sessionsResponse([session({ status: 'FAILED', mergeRequest: null })]));
      await createComponent({ canCreateSecret });

      expect(wrapper.findByTestId('duo-try-again').exists()).toBe(false);
    },
  );

  it.each`
    status              | text
    ${'INPUT_REQUIRED'} | ${'Awaiting your input'}
    ${'PAUSED'}         | ${'Paused'}
    ${null}             | ${'No longer available'}
  `(
    'shows "$text" for the status $status, without Try again, and stops checking the sessions',
    async ({ status, text }) => {
      jest.useFakeTimers();
      sessionsHandler = jest
        .fn()
        .mockResolvedValue(sessionsResponse([session({ status, mergeRequest: null })]));
      await createComponent();
      jest.advanceTimersByTime(60000);

      expect(findSessions().at(0).text()).toContain(text);
      expect(wrapper.findByTestId('duo-try-again').exists()).toBe(false);
      expect(sessionsHandler).toHaveBeenCalledTimes(1);
    },
  );

  describe('when a secret failed', () => {
    it.each`
      state                | firstSession                                                  | message
      ${'running'}         | ${{ status: 'RUNNING', mergeRequest: null }}                  | ${'GitLab Duo is preparing a draft merge request for the 2 secrets that were created.'}
      ${'not started'}     | ${{ error: 'No secrets were created', secretNames: [] }}      | ${"GitLab Duo didn't prepare a draft merge request because no secrets were created."}
      ${'failed to start'} | ${{ error: 'Not enabled', status: null, mergeRequest: null }} | ${null}
      ${'completed'}       | ${{}}                                                         | ${null}
    `('explains a $state first session', async ({ firstSession, message }) => {
      sessionsHandler = jest.fn().mockResolvedValue(sessionsResponse([session(firstSession)]));
      await createComponent();

      if (message) {
        expect(wrapper.text()).toContain(message);
      } else {
        expect(wrapper.text()).not.toContain('Retry a failed secret');
      }
    });

    it('does not point a user who cannot create secrets to Retry', async () => {
      sessionsHandler = jest
        .fn()
        .mockResolvedValue(sessionsResponse([session({ status: 'RUNNING', mergeRequest: null })]));
      await createComponent({ canCreateSecret: false });

      expect(wrapper.text()).not.toContain('Retry a failed secret');
    });
  });

  describe("with a session that didn't start", () => {
    const createWithReason = (errorReason) => {
      sessionsHandler = jest
        .fn()
        .mockResolvedValue(
          sessionsResponse([
            session({ error: 'Not enabled', errorReason, status: null, mergeRequest: null }),
          ]),
        );
      return createComponent();
    };

    it.each`
      errorReason                | text
      ${'FLOW_NOT_ENABLED'}      | ${"GitLab Duo Agent Platform or the Developer flow is turned off for this project, or the user who ran the import or the last retry can't run the flow. Contact a project owner, your group owner, or your instance administrator to turn it on or give access, then try again."}
      ${'UNSUPPORTED_JOB_NAMES'} | ${"The jobs that use the imported variables have names that GitLab Duo can't use. Rename the jobs, then try again, or update them manually."}
      ${'ACCESS_LOST'}           | ${"The user who ran the import or the last retry didn't have permission to manage CI/CD variables and create secrets in this project. Try again."}
      ${'PROJECT_INACTIVE'}      | ${'This project was archived or scheduled for deletion when GitLab Duo tried to start. Try again.'}
    `('says what to fix for the reason $errorReason', async ({ errorReason, text }) => {
      await createWithReason(errorReason);

      const row = findSessions().at(0).text();
      expect(row).toContain("Your secrets were created, but GitLab Duo couldn't start.");
      expect(row).toContain(text);
      expect(row).not.toContain('Not enabled');
      expect(row).not.toContain('Troubleshoot GitLab Duo');
    });

    it.each(['START_FAILED', null])(
      'links to troubleshooting for the reason %s',
      async (errorReason) => {
        await createWithReason(errorReason);

        const row = findSessions().at(0).text();
        expect(row).toContain("Your secrets were created, but GitLab Duo couldn't start.");
        expect(row).toContain('Troubleshoot GitLab Duo');
        expect(row).not.toContain('Not enabled');
      },
    );
  });

  describe('while a session runs', () => {
    const advance = (ms) => {
      jest.advanceTimersByTime(ms);
      return apollo.resolveQuery(getDuoSessionsQuery);
    };

    beforeEach(() => {
      jest.useFakeTimers();
      sessionsHandler = jest
        .fn()
        .mockResolvedValue(sessionsResponse([session({ status: 'RUNNING', mergeRequest: null })]));
    });

    afterEach(() => {
      Visibility.hidden.mockReset();
    });

    it('checks the sessions again every 2 seconds', async () => {
      await createComponent();
      await advance(2000);

      expect(sessionsHandler).toHaveBeenCalledTimes(2);
    });

    it('checks them less often while nothing changes', async () => {
      await createComponent();
      await advance(2000);
      await advance(3999);

      expect(sessionsHandler).toHaveBeenCalledTimes(2);

      await advance(1);

      expect(sessionsHandler).toHaveBeenCalledTimes(3);
    });

    describe('when it unmounts', () => {
      it('stops checking them', async () => {
        await createComponent();
        wrapper.destroy();
        jest.advanceTimersByTime(2000);

        expect(sessionsHandler).toHaveBeenCalledTimes(1);
      });
    });

    it('does not check them while the tab is hidden', async () => {
      Visibility.hidden.mockReturnValue(true);
      await createComponent();
      await advance(2000);

      expect(sessionsHandler).toHaveBeenCalledTimes(1);
    });

    it('stops checking them after a request fails', async () => {
      await createComponent({ run: mockRun({ state: 'RUNNING' }) });
      jest.advanceTimersByTime(2000);
      await apollo.rejectQuery(getDuoSessionsQuery, new Error('Network error'));
      jest.advanceTimersByTime(2000);

      expect(sessionsHandler).toHaveBeenCalledTimes(2);
      expect(createAlert).toHaveBeenCalledWith(
        expect.objectContaining({ message: 'Could not load the GitLab Duo sessions.' }),
      );
    });
  });

  describe.each`
    description                              | initialState
    ${'when the run stops'}                  | ${'RUNNING'}
    ${'when it opens after the run stopped'} | ${'FINISHED'}
  `('$description, before its session is recorded', ({ initialState }) => {
    beforeEach(async () => {
      jest.useFakeTimers();
      sessionsHandler = jest.fn().mockResolvedValue(sessionsResponse([]));
      await createComponent({ run: mockRun({ state: initialState }) });
      await wrapper.setProps({ run: mockRun({ state: 'FINISHED' }) });
    });

    it('keeps checking for the session for a while', async () => {
      jest.advanceTimersByTime(2000);
      await apollo.resolveQuery(getDuoSessionsQuery);

      expect(sessionsHandler).toHaveBeenCalledTimes(2);

      jest.advanceTimersByTime(30000);
      await nextTick();
      const calls = sessionsHandler.mock.calls.length;
      jest.advanceTimersByTime(30000);

      expect(sessionsHandler).toHaveBeenCalledTimes(calls);
    });
  });

  describe('while the first session is expected', () => {
    beforeEach(async () => {
      jest.useFakeTimers();
      sessionsHandler = jest.fn().mockResolvedValue(sessionsResponse([]));
      await createComponent({ isExpected: true });
    });

    it('shows a waiting row until the wait is over', async () => {
      expect(wrapper.findByTestId('duo-sessions-summary').text()).toBe(
        '1 session waiting for secret creation',
      );

      jest.advanceTimersByTime(30000);
      await nextTick();

      expect(wrapper.findByTestId('duo-sessions').exists()).toBe(false);
    });
  });
});
