import { GlAlert, GlProgressBar } from '@gitlab/ui';
import Vue, { computed, nextTick, ref } from 'vue';
import VueApollo from 'vue-apollo';
import VueRouter from 'vue-router';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import CiVariablesMigrationBanner from 'ee/ci/secrets/components/ci_variables_migration/ci_variables_migration_banner.vue';
import {
  ENTITY_PROJECT,
  SECRET_MANAGER_STATUS_ACTIVE,
  SECRET_MANAGER_STATUS_PROVISIONING,
} from 'ee/ci/secrets/constants';
import { SECRETS_MANAGER_CONTEXT_CONFIG } from 'ee/ci/secrets/context_config';
import createRouter from 'ee/ci/secrets/router';
import getCountQuery from 'ee/ci/secrets/graphql/queries/get_ci_variables_secrets_migration_count.query.graphql';
import { mockCountResponse, mockRun } from './mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);
Vue.use(VueRouter);

describe('CiVariablesMigrationBanner', () => {
  let wrapper;
  let countHandler;
  let run;
  let hasWatchedRun;
  let hasRunError;
  let canCreateSecret;
  let hasNoReadAccess;
  let isOpenbaoHealthy;
  let secretManagerStatus;
  let router;

  const lastRunRoute = { name: 'import-variables', query: { step: '3' } };
  const unavailableCountResponse = {
    data: {
      secretsManager: { __typename: 'ProjectSecretsManager', ciVariablesSecretsMigration: null },
    },
  };

  const createComponent = async () => {
    wrapper = mountExtended(CiVariablesMigrationBanner, {
      apolloProvider: createMockApollo([[getCountQuery, countHandler]]),
      provide: {
        canCreateSecret: computed(() => canCreateSecret.value),
        ciVariablesMigrationRun: computed(() => run.value),
        contextConfig: SECRETS_MANAGER_CONTEXT_CONFIG[ENTITY_PROJECT],
        fullPath: 'path/to/project',
        hasCiVariablesMigrationRunError: computed(() => hasRunError.value),
        hasWatchedCiVariablesMigrationRun: computed(() => hasWatchedRun.value),
        hasNoReadAccess: computed(() => hasNoReadAccess.value),
        isOpenbaoHealthy: computed(() => isOpenbaoHealthy.value),
        secretManagerStatus: computed(() => secretManagerStatus.value),
      },
      router,
    });
    await waitForPromises();
  };

  const findCallToAction = () => wrapper.findByTestId('migration-call-to-action');
  const findProgress = () => wrapper.findByTestId('migration-progress');
  const findReviewButton = () => wrapper.findComponentByTestId('review-variables-button');
  const findLastRunButton = () => wrapper.findComponentByTestId('view-last-run-button');
  const findDetailsButton = () => wrapper.findComponentByTestId('view-details-button');
  const findDismissProgressButton = () => wrapper.findComponentByTestId('dismiss-progress-button');
  const findProgressBar = () => wrapper.findComponent(GlProgressBar);

  beforeEach(() => {
    countHandler = jest.fn().mockResolvedValue(mockCountResponse(4));
    run = ref(null);
    hasWatchedRun = ref(false);
    hasRunError = ref(false);
    canCreateSecret = ref(true);
    hasNoReadAccess = ref(false);
    isOpenbaoHealthy = ref(true);
    secretManagerStatus = ref(SECRET_MANAGER_STATUS_ACTIVE);
    router = createRouter('/-/secrets');
  });

  afterEach(() => {
    localStorage.clear();
  });

  describe('call to action', () => {
    describe('with variables that look like secrets', () => {
      beforeEach(async () => {
        await createComponent();
      });

      it('offers to review them', () => {
        expect(countHandler).toHaveBeenCalledWith({ fullPath: 'path/to/project' });
        expect(findCallToAction().text()).toContain('4 project variables look like secrets.');
        expect(findCallToAction().text()).not.toContain('At least');
        expect(findReviewButton().text()).toBe('Review 4 variables');
        expect(findReviewButton().props('to')).toEqual({ name: 'import-variables' });
        expect(findLastRunButton().exists()).toBe(false);
      });
    });

    describe('with a large count', () => {
      beforeEach(async () => {
        countHandler.mockResolvedValue(mockCountResponse(1500));
        await createComponent();
      });

      it('formats the count', () => {
        expect(findCallToAction().text()).toContain('1,500 project variables look like secrets.');
        expect(findReviewButton().text()).toBe('Review 1,500 variables');
      });
    });

    describe.each(['SCANNING', 'FAILED'])('when the scan is %s', (scanStatus) => {
      beforeEach(async () => {
        countHandler.mockResolvedValue(mockCountResponse(4, scanStatus));
        await createComponent();
      });

      it('says the count is a minimum', () => {
        expect(findCallToAction().text()).toContain(
          'At least 4 project variables look like secrets.',
        );
      });
    });

    describe('when there is a last run', () => {
      beforeEach(async () => {
        run.value = mockRun({ state: 'FINISHED', createdCount: 2 });
        await createComponent();
      });

      it('links to it', () => {
        expect(findLastRunButton().props('to')).toEqual(lastRunRoute);
      });
    });

    describe('when the run query fails', () => {
      beforeEach(async () => {
        run.value = undefined;
        hasRunError.value = true;
        await createComponent();
      });

      it('still offers to review the variables', () => {
        expect(findCallToAction().exists()).toBe(true);
      });
    });

    describe.each`
      description                          | response                    | runValue
      ${'no variable looks like a secret'} | ${mockCountResponse(0)}     | ${null}
      ${'the import is not available'}     | ${unavailableCountResponse} | ${null}
      ${'the run query has not answered'}  | ${mockCountResponse(4)}     | ${undefined}
    `('when $description', ({ response, runValue }) => {
      beforeEach(async () => {
        countHandler.mockResolvedValue(response);
        run.value = runValue;
        await createComponent();
        // Apollo rethrows an error from `update` in a timer, so flush it before the test ends.
        jest.runOnlyPendingTimers();
      });

      it('is hidden', () => {
        expect(findCallToAction().exists()).toBe(false);
        expect(Sentry.captureException).not.toHaveBeenCalled();
      });
    });

    describe.each`
      description                         | canCreate | openbaoHealthy | status
      ${'the user cannot create secrets'} | ${false}  | ${true}        | ${SECRET_MANAGER_STATUS_ACTIVE}
      ${'OpenBao is unhealthy'}           | ${true}   | ${false}       | ${SECRET_MANAGER_STATUS_ACTIVE}
      ${'Secrets Manager is not active'}  | ${true}   | ${true}        | ${SECRET_MANAGER_STATUS_PROVISIONING}
      ${'the status has not loaded'}      | ${true}   | ${true}        | ${undefined}
    `('when $description', ({ canCreate, openbaoHealthy, status }) => {
      beforeEach(async () => {
        canCreateSecret.value = canCreate;
        isOpenbaoHealthy.value = openbaoHealthy;
        secretManagerStatus.value = status;
        await createComponent();
      });

      it('skips the count and is hidden', () => {
        expect(countHandler).not.toHaveBeenCalled();
        expect(findCallToAction().exists()).toBe(false);
      });
    });

    describe('when the user cannot list secrets', () => {
      beforeEach(async () => {
        hasNoReadAccess.value = true;
        await createComponent();
      });

      it('skips the count and is hidden', () => {
        expect(countHandler).not.toHaveBeenCalled();
        expect(findCallToAction().exists()).toBe(false);
      });
    });

    it.each`
      description                  | gate                     | blockedValue
      ${'OpenBao becomes healthy'} | ${'isOpenbaoHealthy'}    | ${false}
      ${'the status loads'}        | ${'secretManagerStatus'} | ${undefined}
    `('shows once $description', async ({ gate, blockedValue }) => {
      const gateRef = { isOpenbaoHealthy, secretManagerStatus }[gate];
      const readyValue = gateRef.value;
      gateRef.value = blockedValue;
      await createComponent();

      expect(countHandler).not.toHaveBeenCalled();

      gateRef.value = readyValue;
      await waitForPromises();

      expect(countHandler).toHaveBeenCalledTimes(1);
      expect(findCallToAction().exists()).toBe(true);
    });

    describe('after the user dismisses it', () => {
      beforeEach(async () => {
        await createComponent();
        wrapper.findComponentByTestId('dismiss-call-to-action-button').vm.$emit('click');
        await nextTick();
      });

      it('is hidden', () => {
        expect(findCallToAction().exists()).toBe(false);
      });

      describe('when the page loads again with the same count', () => {
        beforeEach(async () => {
          await createComponent();
        });

        it('stays hidden', () => {
          expect(findCallToAction().exists()).toBe(false);
        });
      });

      describe('when the page loads again with a new count', () => {
        beforeEach(async () => {
          countHandler.mockResolvedValue(mockCountResponse(5));
          await createComponent();
        });

        it('shows again', () => {
          expect(findCallToAction().exists()).toBe(true);
        });
      });
    });

    it('reports a count error and stays hidden', async () => {
      countHandler.mockRejectedValue(new Error('Failed'));
      await createComponent();

      expect(Sentry.captureException).toHaveBeenCalledTimes(1);
      expect(findCallToAction().exists()).toBe(false);
    });
  });

  describe('progress', () => {
    it('shows a running import instead of the call to action', async () => {
      run.value = mockRun({ waitingCount: 1, createdCount: 1 });
      await createComponent();

      expect(findProgress().find('h2').text()).toBe('Creating 2 secrets from your CI/CD variables');
      expect(wrapper.findByTestId('progress-summary').text()).toBe('1 of 2 created');
      expect(findProgressBar().props()).toMatchObject({ value: 1, max: 2, variant: 'default' });
      expect(findDetailsButton().text()).toBe('View progress');
      expect(findDetailsButton().props('to')).toEqual(lastRunRoute);
      expect(findDismissProgressButton().exists()).toBe(false);
      expect(findCallToAction().exists()).toBe(false);
    });

    it('shows the call to action instead of a stale run after the run query fails', async () => {
      run.value = mockRun({ waitingCount: 1, createdCount: 1 });
      hasRunError.value = true;
      await createComponent();

      expect(findProgress().exists()).toBe(false);
      expect(findCallToAction().exists()).toBe(true);
    });

    it('does not show a running import to a user who cannot list secrets', async () => {
      run.value = mockRun({ waitingCount: 1, createdCount: 1 });
      hasNoReadAccess.value = true;
      await createComponent();

      expect(findProgress().exists()).toBe(false);
      expect(findCallToAction().exists()).toBe(false);
    });

    it('does not show an ended run that the app did not see running', async () => {
      run.value = mockRun({ state: 'FINISHED', createdCount: 2 });
      await createComponent();

      expect(findProgress().exists()).toBe(false);
    });

    describe('when a run the app saw running ends', () => {
      beforeEach(() => {
        hasWatchedRun.value = true;
      });

      describe.each`
        state            | counts                                  | variant      | title
        ${'FINISHED'}    | ${{ createdCount: 2 }}                  | ${'success'} | ${'Finished creating secrets from your CI/CD variables'}
        ${'INTERRUPTED'} | ${{ createdCount: 1, waitingCount: 1 }} | ${'warning'} | ${'Stopped creating secrets from your CI/CD variables'}
      `('as $state', ({ state, counts, variant, title }) => {
        beforeEach(async () => {
          run.value = mockRun({ state, ...counts });
          await createComponent();
        });

        it('shows the run until it is dismissed', () => {
          expect(findProgress().find('h2').text()).toBe(title);
          expect(findProgress().text()).not.toContain('Leaving this page will not interrupt');
          expect(findProgressBar().props('variant')).toBe(variant);
          expect(findDetailsButton().text()).toBe('View details');

          findDismissProgressButton().vm.$emit('click');

          expect(wrapper.emitted('ci-variables-migration-run-dismissed')).toHaveLength(1);
        });
      });

      describe('with failures', () => {
        beforeEach(async () => {
          run.value = mockRun({ state: 'FINISHED', createdCount: 3, failedCount: 1 });
          await createComponent();
        });

        it('points to them', async () => {
          expect(findProgressBar().props('variant')).toBe('warning');
          expect(wrapper.findComponent(GlAlert).text()).toContain(
            'Some variables failed to import into GitLab Secrets Manager.',
          );
          expect(findDetailsButton().exists()).toBe(false);

          wrapper.findComponent(GlAlert).vm.$emit('primary-action');
          await waitForPromises();

          expect(router.currentRoute).toMatchObject(lastRunRoute);
        });
      });
    });

    it('asks for the secrets list to refresh as the same run creates secrets', async () => {
      run.value = mockRun({ waitingCount: 2 });
      await createComponent();

      run.value = mockRun({ waitingCount: 1, createdCount: 1 });
      await nextTick();
      run.value = mockRun({ id: 'gid://gitlab/Run/2', waitingCount: 1, createdCount: 1 });
      await nextTick();

      expect(wrapper.emitted('secrets-created')).toHaveLength(1);
    });

    describe('when the run ends', () => {
      beforeEach(async () => {
        run.value = mockRun({ waitingCount: 1 });
        await createComponent();

        run.value = mockRun({ state: 'FINISHED', createdCount: 1 });
        await waitForPromises();
      });

      it('refetches the count', () => {
        expect(countHandler).toHaveBeenCalledTimes(2);
      });

      it('asks for the secrets list to refresh once', () => {
        expect(wrapper.emitted('secrets-created')).toHaveLength(1);
      });
    });

    describe('while a list refresh is waiting', () => {
      beforeEach(async () => {
        global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = 100;
        run.value = mockRun({ waitingCount: 3 });
        await createComponent();

        run.value = mockRun({ waitingCount: 2, createdCount: 1 });
        await nextTick();
        run.value = mockRun({ waitingCount: 1, createdCount: 2 });
        await nextTick();
      });

      afterEach(() => {
        global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = undefined;
      });

      describe('when the banner unmounts', () => {
        let timerCount;

        beforeEach(() => {
          timerCount = jest.getTimerCount();
          wrapper.unmount();
        });

        it('cancels the waiting refresh', () => {
          expect(jest.getTimerCount()).toBe(timerCount - 1);
        });
      });

      describe('when the run ends', () => {
        let refreshCount;

        beforeEach(async () => {
          refreshCount = wrapper.emitted('secrets-created')?.length ?? 0;
          run.value = mockRun({ state: 'FINISHED', createdCount: 2, failedCount: 1 });
          await nextTick();
        });

        it('asks for the secrets list to refresh right away', () => {
          expect(wrapper.emitted('secrets-created')).toHaveLength(refreshCount + 1);
        });

        describe('after the refresh interval', () => {
          beforeEach(() => {
            jest.advanceTimersByTime(100);
          });

          it('does not ask for the secrets list to refresh again', () => {
            expect(wrapper.emitted('secrets-created')).toHaveLength(refreshCount + 1);
          });
        });
      });
    });
  });
});
