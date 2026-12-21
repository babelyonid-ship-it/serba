import { GlAlert } from '@gitlab/ui';
import Vue, { computed, nextTick, reactive, ref } from 'vue';
import VueApollo from 'vue-apollo';
import Visibility from 'visibilityjs';
import { RouterLinkStub } from '@vue/test-utils';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { createAlert } from '~/alert';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import CiVariablesMigrationPage from 'ee/ci/secrets/components/ci_variables_migration/ci_variables_migration_page.vue';
import CreateSecretsStep from 'ee/ci/secrets/components/ci_variables_migration/create_secrets_step.vue';
import DuoSessions from 'ee/ci/secrets/components/ci_variables_migration/duo_sessions.vue';
import MigrationSteps from 'ee/ci/secrets/components/ci_variables_migration/migration_steps.vue';
import ReviewVariablesStep from 'ee/ci/secrets/components/ci_variables_migration/review_variables_step.vue';
import SelectVariablesStep from 'ee/ci/secrets/components/ci_variables_migration/select_variables_step.vue';
import UpdateJobsWithDuoCard from 'ee/ci/secrets/components/ci_variables_migration/update_jobs_with_duo_card.vue';
import {
  ENTITY_GROUP,
  ENTITY_PROJECT,
  MIGRATION_CANDIDATES_MAX_PAGES,
  MIGRATION_SCAN_POLL_DURATION,
  SECRET_MANAGER_STATUS_ACTIVE,
  SECRET_MANAGER_STATUS_DEPROVISIONING,
  SECRET_MANAGER_STATUS_PROVISIONING,
} from 'ee/ci/secrets/constants';
import { SECRETS_MANAGER_CONTEXT_CONFIG } from 'ee/ci/secrets/context_config';
import getCandidatesQuery from 'ee/ci/secrets/graphql/queries/get_ci_variables_secrets_migration.query.graphql';
import getScanStatusQuery from 'ee/ci/secrets/graphql/queries/get_ci_variables_secrets_migration_scan_status.query.graphql';
import getOpenbaoHealthQuery from 'ee/ci/secrets/graphql/queries/get_openbao_health.query.graphql';
import startMutation from 'ee/ci/secrets/graphql/mutations/start_ci_variables_secrets_migration.mutation.graphql';
import startWithDuoMutation from 'ee/ci/secrets/graphql/mutations/start_ci_variables_secrets_migration_with_duo.mutation.graphql';
import {
  mockCandidate,
  mockCandidates,
  mockMigration,
  mockMigrationResponse,
  mockRun,
  mockScanStatusResponse,
  mockStartResponse,
} from './mock_data';

jest.mock('~/alert');
jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

describe('CiVariablesMigrationPage', () => {
  let wrapper;
  let apollo;
  let candidatesHandler;
  let scanStatusHandler;
  let startHandler;
  let startWithDuoHandler;
  let healthHandler;
  let mockRouter;
  let route;
  let run;
  let isRunLoading;
  let hasRunError;
  let status;
  let canCreateSecret;
  let hasNoReadAccess;
  const dismissAlert = jest.fn();

  const gid = (id) => `gid://gitlab/Ci::Variable/${id}`;

  const createComponent = ({ context = ENTITY_PROJECT, query = {} } = {}) => {
    apollo = createControlledMockApollo([
      [getCandidatesQuery, candidatesHandler],
      [getScanStatusQuery, scanStatusHandler],
      [startMutation, startHandler],
      [startWithDuoMutation, startWithDuoHandler],
      [getOpenbaoHealthQuery, healthHandler],
    ]);

    route = reactive({ query });

    wrapper = shallowMountExtended(CiVariablesMigrationPage, {
      apolloProvider: apollo.apolloProvider,
      provide: {
        canCreateSecret: computed(() => canCreateSecret.value),
        ciVariablesMigrationRun: computed(() => run.value),
        contextConfig: SECRETS_MANAGER_CONTEXT_CONFIG[context],
        fullPath: 'path/to/project',
        hasCiVariablesMigrationRunError: computed(() => hasRunError.value),
        hasNoReadAccess: computed(() => hasNoReadAccess.value),
        isCiVariablesMigrationRunLoading: computed(() => isRunLoading.value),
        secretManagerStatus: computed(() => status.value),
      },
      mocks: { $router: mockRouter, $route: route },
      stubs: { RouterLink: RouterLinkStub },
    });
  };

  const loadComponent = async (options) => {
    createComponent(options);
    await apollo.resolveQuery(getCandidatesQuery);
  };

  const findSelectStep = () => wrapper.findComponent(SelectVariablesStep);
  const findReviewStep = () => wrapper.findComponent(ReviewVariablesStep);
  const findReviewButton = () => wrapper.findComponentByTestId('review-button');
  const findBackButton = () => wrapper.findComponentByTestId('back-button');
  const findCreateButton = () => wrapper.findComponentByTestId('create-secrets-button');
  const findCreateStep = () => wrapper.findComponent(CreateSecretsStep);

  const goToReview = async () => {
    findReviewButton().vm.$emit('click');
    await nextTick();
  };

  beforeEach(() => {
    mockRouter = { replace: jest.fn() };
    run = ref(null);
    isRunLoading = ref(false);
    hasRunError = ref(false);
    status = ref(SECRET_MANAGER_STATUS_ACTIVE);
    canCreateSecret = ref(true);
    hasNoReadAccess = ref(false);
    candidatesHandler = jest.fn().mockResolvedValue(mockMigrationResponse());
    scanStatusHandler = jest.fn().mockResolvedValue(mockScanStatusResponse('SCANNING'));
    startHandler = jest.fn().mockResolvedValue(mockStartResponse());
    startWithDuoHandler = jest.fn().mockResolvedValue(mockStartResponse({ withDuo: true }));
    healthHandler = jest.fn().mockResolvedValue({ data: { openbaoHealth: true } });
    createAlert.mockReturnValue({ dismiss: dismissAlert });
  });

  describe('while the variables load', () => {
    beforeEach(() => {
      createComponent();
    });

    it('requests the candidates for the project', () => {
      expect(candidatesHandler).toHaveBeenCalledWith({
        fullPath: 'path/to/project',
        after: null,
        withJobNames: true,
      });
    });

    it('shows the first step in a loading state', () => {
      expect(wrapper.findComponent(MigrationSteps).props('currentStep')).toBe(1);
      expect(findSelectStep().props('isLoading')).toBe(true);
      expect(findReviewButton().exists()).toBe(false);
    });

    it('says the variables are not deleted', () => {
      expect(wrapper.findComponent(GlAlert).text()).toBe(
        "Your CI/CD variables won't be deleted. Your jobs keep using them until you update the jobs to use your secrets.",
      );
    });
  });

  describe('when the variables load', () => {
    beforeEach(async () => {
      await loadComponent();
    });

    it('lists the candidates by key, oldest first, with every one selected', () => {
      expect(findSelectStep().props('count')).toBe(4);
      expect(findSelectStep().props('selectedIds')).toEqual([gid(9), gid(11), gid(10), gid(12)]);
      expect(
        findSelectStep()
          .props('candidates')
          .map(({ variable }) => variable.id),
      ).toEqual([gid(9), gid(11), gid(10), gid(12)]);
    });

    it('disables the review button without a selection', async () => {
      findSelectStep().vm.$emit('select', []);
      await nextTick();

      expect(findReviewButton().props('disabled')).toBe(true);
    });

    it('does not redirect', () => {
      expect(mockRouter.replace).not.toHaveBeenCalled();
    });
  });

  describe('when the project can store fewer secrets than there are variables', () => {
    beforeEach(async () => {
      candidatesHandler.mockResolvedValue(
        mockMigrationResponse(mockMigration({ remainingSecrets: 2 })),
      );
      await loadComponent();
    });

    it('selects the variables in list order, up to the limit', () => {
      expect(findSelectStep().props('selectedIds')).toEqual([gid(9), gid(11)]);
    });
  });

  describe('when the Secret Detection scan failed', () => {
    beforeEach(async () => {
      candidatesHandler.mockResolvedValue(
        mockMigrationResponse(mockMigration({ scanStatus: 'FAILED' })),
      );
      await loadComponent();
    });

    it('lists the candidates and says the scan failed', () => {
      expect(findSelectStep().props()).toMatchObject({
        isLoading: false,
        isScanning: false,
        isScanFailed: true,
        selectedIds: [gid(9), gid(11), gid(10), gid(12)],
      });
    });
  });

  describe('while the Secret Detection scan runs', () => {
    const scanning = mockMigrationResponse(mockMigration({ scanStatus: 'SCANNING' }));
    const ruleMatch = mockCandidate({ id: 13, key: 'BUILD_TOKEN', kind: 'SECRET_DETECTION_RULE' });
    const finishedMigration = (options) =>
      mockMigrationResponse(mockMigration({ nodes: [ruleMatch, ...mockCandidates], ...options }));

    const advance = async (time) => {
      jest.advanceTimersByTime(time);
      await nextTick();
    };

    const resolveStatus = (scanStatus) =>
      apollo.resolveQuery(getScanStatusQuery, mockScanStatusResponse(scanStatus));

    beforeEach(async () => {
      candidatesHandler.mockResolvedValue(scanning);
      await loadComponent();
    });

    it('keeps the first step loading, with nothing selected', () => {
      expect(findSelectStep().props()).toMatchObject({ isLoading: true, selectedIds: [] });
      expect(findReviewButton().exists()).toBe(false);
    });

    it('checks the status alone, backing off from half a second to 8 seconds', async () => {
      expect(scanStatusHandler).toHaveBeenCalledTimes(1);

      for (const interval of [500, 1000, 2000, 4000, 8000, 8000]) {
        const calls = scanStatusHandler.mock.calls.length;
        // eslint-disable-next-line no-await-in-loop
        await resolveStatus('SCANNING');
        // eslint-disable-next-line no-await-in-loop
        await advance(interval - 1);

        expect(scanStatusHandler).toHaveBeenCalledTimes(calls);

        // eslint-disable-next-line no-await-in-loop
        await advance(1);

        expect(scanStatusHandler).toHaveBeenCalledTimes(calls + 1);
      }

      expect(candidatesHandler).toHaveBeenCalledTimes(1);
    });

    it('lists the candidates once the scan ends, selecting in list order up to the limit', async () => {
      await resolveStatus('FINISHED');
      await apollo.resolveQuery(getCandidatesQuery, finishedMigration({ remainingSecrets: 4 }));

      expect(candidatesHandler).toHaveBeenCalledTimes(2);
      expect(findSelectStep().props()).toMatchObject({
        isLoading: false,
        isScanning: false,
        remainingSecrets: 4,
        selectedIds: [gid(9), gid(11), gid(13), gid(10)],
      });
      expect(findReviewButton().exists()).toBe(true);
    });

    describe('when the scan ends', () => {
      beforeEach(async () => {
        await resolveStatus('SCANNING');
        await advance(500);
        await resolveStatus('FINISHED');
        await apollo.resolveQuery(getCandidatesQuery, finishedMigration());
        await advance(MIGRATION_SCAN_POLL_DURATION);
      });

      it('stops checking', () => {
        expect(scanStatusHandler).toHaveBeenCalledTimes(2);
      });
    });

    describe('when the candidates still say the scan runs after the status says it ended', () => {
      beforeEach(async () => {
        await resolveStatus('FINISHED');
        await apollo.resolveQuery(getCandidatesQuery, scanning);
        await advance(500);
      });

      it('keeps waiting and checks the status again', () => {
        expect(scanStatusHandler).toHaveBeenCalledTimes(2);
        expect(findSelectStep().props('isLoading')).toBe(true);
      });

      it('keeps backing off instead of starting over', async () => {
        await resolveStatus('FINISHED');
        await apollo.resolveQuery(getCandidatesQuery, scanning);
        await advance(999);

        expect(scanStatusHandler).toHaveBeenCalledTimes(2);

        await advance(1);

        expect(scanStatusHandler).toHaveBeenCalledTimes(3);
      });

      it('lists the candidates once the next check says the scan ended', async () => {
        await resolveStatus('FINISHED');

        expect(candidatesHandler).toHaveBeenCalledTimes(3);
      });
    });

    describe('the next time the page waits for a scan', () => {
      let calls;

      beforeEach(async () => {
        await resolveStatus('SCANNING');
        await advance(500);
        await resolveStatus('SCANNING');
        await advance(1000);
        await resolveStatus('FINISHED');
        await apollo.resolveQuery(getCandidatesQuery, finishedMigration());
        route.query = { step: '3' };
        await nextTick();
        route.query = {};
        await nextTick();
        await apollo.resolveQuery(getCandidatesQuery, scanning);
        await resolveStatus('SCANNING');
        calls = scanStatusHandler.mock.calls.length;
      });

      it('starts over at half a second', async () => {
        await advance(499);

        expect(scanStatusHandler).toHaveBeenCalledTimes(calls);

        await advance(1);

        expect(scanStatusHandler).toHaveBeenCalledTimes(calls + 1);
      });
    });

    it('does not check again while the tab is hidden', async () => {
      jest.spyOn(Visibility, 'hidden').mockReturnValue(true);
      await resolveStatus('SCANNING');
      await advance(MIGRATION_SCAN_POLL_DURATION - 1);

      expect(scanStatusHandler).toHaveBeenCalledTimes(1);
    });

    it('does not check again after the page closes during a check', async () => {
      wrapper.unmount();
      await resolveStatus('SCANNING');
      await advance(MIGRATION_SCAN_POLL_DURATION);

      expect(scanStatusHandler).toHaveBeenCalledTimes(1);
      expect(candidatesHandler).toHaveBeenCalledTimes(1);
    });

    describe('when the page moves to the progress step', () => {
      beforeEach(async () => {
        await resolveStatus('SCANNING');
        route.query = { step: '3' };
        await nextTick();
        await advance(MIGRATION_SCAN_POLL_DURATION);
      });

      it('stops checking', () => {
        expect(scanStatusHandler).toHaveBeenCalledTimes(1);
        expect(candidatesHandler).toHaveBeenCalledTimes(1);
      });
    });

    it('lists what the candidates hold after the time limit, and stops checking', async () => {
      await resolveStatus('SCANNING');
      await advance(MIGRATION_SCAN_POLL_DURATION);
      await apollo.resolveQuery(getCandidatesQuery, scanning);
      const calls = scanStatusHandler.mock.calls.length;
      await advance(MIGRATION_SCAN_POLL_DURATION);

      expect(scanStatusHandler).toHaveBeenCalledTimes(calls);
      expect(candidatesHandler).toHaveBeenCalledTimes(2);
      expect(findSelectStep().props()).toMatchObject({
        isLoading: false,
        isScanning: true,
        selectedIds: [gid(9), gid(11), gid(10), gid(12)],
      });
    });

    describe('when the status fails to load', () => {
      beforeEach(async () => {
        await apollo.rejectQuery(getScanStatusQuery, new Error('GraphQL error'));
        await apollo.resolveQuery(getCandidatesQuery, scanning);
        await advance(MIGRATION_SCAN_POLL_DURATION);
      });

      it('reports the error once and lists the candidates', () => {
        expect(scanStatusHandler).toHaveBeenCalledTimes(1);
        expect(Sentry.captureException).toHaveBeenCalledTimes(1);
        expect(findSelectStep().props()).toMatchObject({ isLoading: false, isScanning: true });
      });
    });

    describe('when the candidates fail to load after the scan', () => {
      beforeEach(async () => {
        await resolveStatus('FINISHED');
        await apollo.rejectQuery(getCandidatesQuery, new Error('GraphQL error'));
        await advance(MIGRATION_SCAN_POLL_DURATION);
      });

      it('shows only an alert', () => {
        expect(scanStatusHandler).toHaveBeenCalledTimes(1);
        expect(createAlert).toHaveBeenCalledTimes(1);
        expect(findSelectStep().exists()).toBe(false);
        expect(findCreateStep().exists()).toBe(false);
      });
    });
  });

  describe('when the candidates span several pages', () => {
    const [newest, ...older] = mockCandidates;
    const firstPage = mockMigrationResponse(
      mockMigration({ nodes: [newest], count: 4, endCursor: 'cursor-1' }),
    );
    const lastPage = mockMigrationResponse(mockMigration({ nodes: older, count: 4 }));

    describe('after the first page loads', () => {
      beforeEach(async () => {
        candidatesHandler.mockResolvedValueOnce(firstPage).mockResolvedValueOnce(lastPage);
        await loadComponent();
      });

      it('keeps loading and requests the next page', () => {
        expect(findSelectStep().props('isLoading')).toBe(true);
        expect(candidatesHandler).toHaveBeenLastCalledWith({
          fullPath: 'path/to/project',
          after: 'cursor-1',
          withJobNames: true,
        });
      });

      describe('after the last page loads', () => {
        beforeEach(async () => {
          await apollo.resolveQuery(getCandidatesQuery);
        });

        it('lists every candidate', () => {
          expect(findSelectStep().props('candidates')).toHaveLength(4);
          expect(findSelectStep().props('selectedIds')).toHaveLength(4);
        });
      });
    });

    describe('when the configuration timed out', () => {
      it('leaves out the job names on the later pages', async () => {
        candidatesHandler.mockResolvedValueOnce(
          mockMigrationResponse(
            mockMigration({
              nodes: [{ ...newest, jobNames: null }],
              count: 4,
              endCursor: 'cursor-1',
            }),
          ),
        );
        await loadComponent();

        expect(candidatesHandler).toHaveBeenLastCalledWith({
          fullPath: 'path/to/project',
          after: 'cursor-1',
          withJobNames: false,
        });
      });

      it('shows the GitLab Duo card for a candidate from a later page', async () => {
        const later = mockCandidate({ id: 9, key: 'LATER_KEY' });
        delete later.jobNames;
        candidatesHandler
          .mockResolvedValueOnce(
            mockMigrationResponse(
              mockMigration({
                duoAvailable: true,
                nodes: [{ ...newest, jobNames: null }],
                count: 2,
                endCursor: 'cursor-1',
              }),
            ),
          )
          .mockResolvedValueOnce(
            mockMigrationResponse(mockMigration({ duoAvailable: true, nodes: [later], count: 2 })),
          );
        await loadComponent();
        await apollo.resolveQuery(getCandidatesQuery);
        findSelectStep().vm.$emit('select', [gid(9)]);
        await goToReview();

        expect(wrapper.findComponent(UpdateJobsWithDuoCard).exists()).toBe(true);
      });
    });

    describe('when the first page says the scan runs', () => {
      beforeEach(async () => {
        candidatesHandler.mockResolvedValue(
          mockMigrationResponse(
            mockMigration({
              nodes: [newest],
              count: 4,
              endCursor: 'cursor-1',
              scanStatus: 'SCANNING',
            }),
          ),
        );
        await loadComponent();
      });

      it('loads only the first page', () => {
        expect(candidatesHandler).toHaveBeenCalledTimes(1);
      });
    });

    describe('when every page says there are more', () => {
      beforeEach(async () => {
        candidatesHandler.mockResolvedValue(firstPage);
        createComponent();
        for (let page = 0; page < MIGRATION_CANDIDATES_MAX_PAGES; page += 1) {
          // eslint-disable-next-line no-await-in-loop
          await apollo.resolveQuery(getCandidatesQuery);
        }
      });

      it('stops after the page limit', () => {
        expect(candidatesHandler).toHaveBeenCalledTimes(10);
        expect(findSelectStep().exists()).toBe(true);
      });
    });

    describe('when the user leaves', () => {
      beforeEach(async () => {
        candidatesHandler.mockResolvedValue(firstPage);
        createComponent();
        wrapper.unmount();
        await apollo.resolveQuery(getCandidatesQuery);
      });

      it('stops requesting pages', () => {
        expect(candidatesHandler).toHaveBeenCalledTimes(1);
      });
    });

    describe('when the user loses import access before the last page loads', () => {
      describe.each`
        description                                | statusValue                             | canCreate
        ${'Secrets Manager stops being active'}    | ${SECRET_MANAGER_STATUS_DEPROVISIONING} | ${true}
        ${'the user can no longer create secrets'} | ${SECRET_MANAGER_STATUS_ACTIVE}         | ${false}
      `('because $description', ({ statusValue, canCreate }) => {
        beforeEach(async () => {
          candidatesHandler.mockResolvedValue(firstPage);
          createComponent();
          status.value = statusValue;
          canCreateSecret.value = canCreate;
          await apollo.resolveQuery(getCandidatesQuery);
        });

        it('redirects to the secrets list', () => {
          expect(mockRouter.replace).toHaveBeenCalledWith({ name: 'index' });
        });

        it('stops requesting pages', () => {
          expect(candidatesHandler).toHaveBeenCalledTimes(1);
        });
      });
    });
  });

  describe('on the review step', () => {
    beforeEach(async () => {
      await loadComponent();
      findSelectStep().vm.$emit('select', [gid(9), gid(11), gid(10)]);
      await goToReview();
    });

    it('shows the second step with the selected variables and their default names', () => {
      expect(wrapper.findComponent(MigrationSteps).props('currentStep')).toBe(2);
      expect(findReviewStep().props('branchOptions')).toEqual(['main', 'release']);
      expect(findReviewStep().props('rows')).toEqual([
        expect.objectContaining({ id: gid(9), key: 'API_KEY', name: 'API_KEY', branch: '*' }),
        expect.objectContaining({ id: gid(11), key: 'API_KEY', name: 'API_KEY_2', branch: '*' }),
        expect.objectContaining({
          id: gid(10),
          key: 'DEPLOY_PASSWORD',
          name: 'DEPLOY_PASSWORD',
          isProtected: true,
          branch: 'main',
        }),
      ]);
    });

    it('keeps edited names and branches after going back', async () => {
      findReviewStep().vm.$emit('update-name', { id: gid(11), name: 'STAGING_KEY' });
      findReviewStep().vm.$emit('update-branch', { id: gid(11), branch: 'release' });
      findBackButton().vm.$emit('click');
      await nextTick();
      await goToReview();

      expect(findReviewStep().props('rows')[1]).toMatchObject({
        name: 'STAGING_KEY',
        branch: 'release',
      });
    });

    it('disables creating secrets while a name has an error', async () => {
      findReviewStep().vm.$emit('update-name', { id: gid(11), name: 'API_KEY' });
      await nextTick();

      expect(findReviewStep().props('errors')).toEqual({
        [gid(11)]: { message: 'Another secret in this list has this name.' },
      });
      expect(findCreateButton().props('disabled')).toBe(true);
    });

    describe('when creating secrets', () => {
      beforeEach(async () => {
        findReviewStep().vm.$emit('update-name', { id: gid(9), name: ' DEFAULT_KEY ' });
        await nextTick();
        findCreateButton().vm.$emit('click');
        await nextTick();
      });

      it('starts the migration with the trimmed names and the branches', () => {
        expect(startHandler).toHaveBeenCalledWith({
          fullPath: 'path/to/project',
          variables: [
            { variableId: gid(9), secretName: 'DEFAULT_KEY', branch: '*' },
            { variableId: gid(11), secretName: 'API_KEY_2', branch: '*' },
            { variableId: gid(10), secretName: 'DEPLOY_PASSWORD', branch: 'main' },
          ],
        });
        expect(findCreateButton().props('loading')).toBe(true);
      });

      it('asks the app for the new run and shows the progress step', async () => {
        await apollo.resolveMutation(startMutation);

        expect(wrapper.emitted('ci-variables-migration-started')).toHaveLength(1);
        expect(mockRouter.replace).toHaveBeenCalledWith({ query: { step: '3' } });
        expect(createAlert).not.toHaveBeenCalled();
      });

      it.each`
        previousRun                                                            | description
        ${mockRun({ id: 'gid://gitlab/Run/0', state: 'FINISHED', items: [] })} | ${'the run that the import replaced'}
        ${null}                                                                | ${'no run'}
      `('waits for the new run while the app still has $description', async ({ previousRun }) => {
        run.value = previousRun;
        mockRouter.replace.mockImplementation(({ query }) => {
          if (query) route.query = query;
        });
        await apollo.resolveMutation(startMutation);
        await nextTick();

        expect(findCreateStep().props('run')).toBe(null);
        expect(mockRouter.replace).not.toHaveBeenCalledWith({ name: 'index' });

        run.value = mockRun({ items: [] });
        await nextTick();

        expect(findCreateStep().props('run')).toEqual(run.value);
      });
    });

    describe('when the migration does not start', () => {
      const start = async (response) => {
        startHandler.mockResolvedValue(response);
        findCreateButton().vm.$emit('click');
        await apollo.resolveMutation(startMutation);
      };

      describe.each`
        errorReason                   | message
        ${'RUN_IN_PROGRESS'}          | ${'Another import is already running in this project. Wait for it to finish before you start a new one.'}
        ${'INVALID_SECRET_NAMES'}     | ${"Some secret names aren't valid or already belong to a secret in GitLab Secrets Manager. Rename them and try again."}
        ${'SECRETS_MANAGER_INACTIVE'} | ${"You can't import CI/CD variables because GitLab Secrets Manager isn't active in this project."}
      `('with the $errorReason reason', ({ errorReason, message }) => {
        beforeEach(async () => {
          await start(mockStartResponse({ run: null, errors: ['Server text'], errorReason }));
        });

        it('explains it', () => {
          expect(createAlert).toHaveBeenCalledWith({ message, captureError: false });
          expect(mockRouter.replace).not.toHaveBeenCalled();
        });
      });

      describe('because the subscription denies it', () => {
        beforeEach(async () => {
          await start(
            mockStartResponse({ run: null, errors: ['Denied'], reason: 'TRIAL_EXPIRED' }),
          );
        });

        it('explains it', () => {
          expect(createAlert).toHaveBeenCalledWith({
            message:
              "Your subscription doesn't allow creating secrets in GitLab Secrets Manager. Contact your subscription owner or billing administrator.",
            captureError: false,
          });
        });
      });

      describe('without a reason', () => {
        beforeEach(async () => {
          await start(mockStartResponse({ run: null, errors: ['Server text'] }));
        });

        it('shows the server error', () => {
          expect(createAlert).toHaveBeenCalledWith({ message: 'Server text', captureError: false });
        });
      });

      describe('when retrying', () => {
        beforeEach(async () => {
          await start(mockStartResponse({ run: null, errorReason: 'RUN_IN_PROGRESS' }));
          findCreateButton().vm.$emit('click');
        });

        it('dismisses the previous error', () => {
          expect(dismissAlert).toHaveBeenCalled();
        });
      });

      describe('because access was lost', () => {
        const accessLost = mockStartResponse({ run: null, errorReason: 'ACCESS_LOST' });

        describe('when OpenBao is healthy', () => {
          beforeEach(async () => {
            await start(accessLost);
            await apollo.resolveQuery(getOpenbaoHealthQuery);
          });

          it('explains it', () => {
            expect(createAlert).toHaveBeenCalledWith({
              message:
                "You don't have permission to manage CI/CD variables and create secrets in this project. Ask a project owner for access.",
              captureError: false,
            });
          });
        });

        describe('when the OpenBao health check fails', () => {
          beforeEach(async () => {
            await start(accessLost);
            await apollo.rejectQuery(getOpenbaoHealthQuery, new Error('Network error'));
          });

          it('explains it', () => {
            expect(createAlert).toHaveBeenCalledWith({
              message:
                "You don't have permission to manage CI/CD variables and create secrets in this project. Ask a project owner for access.",
              captureError: false,
            });
          });
        });

        describe('when OpenBao is down', () => {
          beforeEach(async () => {
            healthHandler.mockResolvedValue({ data: { openbaoHealth: false } });
            await start(accessLost);
            await apollo.resolveQuery(getOpenbaoHealthQuery);
          });

          it('leaves it to the OpenBao health alert', () => {
            expect(createAlert).not.toHaveBeenCalled();
          });
        });
      });

      describe('when the request fails', () => {
        beforeEach(async () => {
          findCreateButton().vm.$emit('click');
          await apollo.rejectMutation(startMutation, new Error('Network error'));
        });

        it('reports the error with a generic message', () => {
          expect(createAlert).toHaveBeenCalledWith({
            message: 'Could not start the import. Reload the page and try again.',
            captureError: true,
            error: expect.any(Error),
          });
          expect(findCreateButton().props('loading')).toBe(false);
        });
      });
    });
  });

  describe('when an import is running', () => {
    beforeEach(() => {
      run.value = mockRun();
      createComponent();
    });

    it('shows its progress instead of a new selection', () => {
      expect(mockRouter.replace).toHaveBeenCalledWith({ query: { step: '3' } });
      expect(candidatesHandler).not.toHaveBeenCalled();
    });
  });

  describe('when an import is running and the user cannot list secrets', () => {
    beforeEach(() => {
      run.value = mockRun();
      hasNoReadAccess.value = true;
      createComponent();
    });

    it('only redirects to the secrets list', () => {
      expect(mockRouter.replace.mock.calls).toEqual([[{ name: 'index' }]]);
    });
  });

  describe('when the last import ended', () => {
    beforeEach(async () => {
      run.value = mockRun({ state: 'FINISHED' });
      await loadComponent();
    });

    it('offers a new selection', () => {
      expect(findSelectStep().exists()).toBe(true);
      expect(mockRouter.replace).not.toHaveBeenCalled();
    });
  });

  describe('before the run query answers', () => {
    beforeEach(async () => {
      run.value = undefined;
      createComponent();
      await nextTick();
    });

    it('shows a running import without loading the candidates', async () => {
      expect(findSelectStep().props('isLoading')).toBe(true);
      expect(candidatesHandler).not.toHaveBeenCalled();

      run.value = mockRun();
      await nextTick();

      expect(mockRouter.replace).toHaveBeenCalledWith({ query: { step: '3' } });
      expect(candidatesHandler).not.toHaveBeenCalled();
    });

    it.each`
      description              | runValue     | hasError
      ${'there is no run'}     | ${null}      | ${false}
      ${'the run query fails'} | ${undefined} | ${true}
    `('loads the candidates once it says $description', async ({ runValue, hasError }) => {
      run.value = runValue;
      hasRunError.value = hasError;
      await nextTick();

      expect(candidatesHandler).toHaveBeenCalledTimes(1);
    });
  });

  describe('on the progress step', () => {
    describe('when the app has the run', () => {
      beforeEach(() => {
        run.value = mockRun({ items: [] });
        createComponent({ query: { step: '3' } });
      });

      it('shows the run without loading the candidates', () => {
        expect(wrapper.findComponent(MigrationSteps).props('currentStep')).toBe(3);
        expect(findCreateStep().props()).toEqual({
          run: run.value,
          canCreateSecret: true,
          hasError: false,
          isRetrying: false,
        });
        expect(wrapper.findComponentByTestId('view-secrets-manager-button').props('to')).toEqual({
          name: 'index',
        });
        expect(candidatesHandler).not.toHaveBeenCalled();
        expect(findSelectStep().exists()).toBe(false);
        expect(mockRouter.replace).not.toHaveBeenCalled();
      });
    });

    describe.each`
      description                        | runValue     | statusValue
      ${'the project has no run'}        | ${null}      | ${SECRET_MANAGER_STATUS_ACTIVE}
      ${'Secrets Manager is not active'} | ${undefined} | ${SECRET_MANAGER_STATUS_PROVISIONING}
    `('when $description', ({ runValue, statusValue }) => {
      beforeEach(() => {
        run.value = runValue;
        status.value = statusValue;
        createComponent({ query: { step: '3' } });
      });

      it('redirects to the secrets list', () => {
        expect(mockRouter.replace.mock.calls).toEqual([[{ name: 'index' }]]);
      });
    });

    describe.each`
      description                | isLoading | hasError
      ${'the run is loading'}    | ${true}   | ${false}
      ${'the run fails to load'} | ${false}  | ${true}
    `('when $description', ({ isLoading, hasError }) => {
      beforeEach(() => {
        isRunLoading.value = isLoading;
        hasRunError.value = hasError;
        createComponent({ query: { step: '3' } });
      });

      it('stays on the progress step', () => {
        expect(mockRouter.replace).not.toHaveBeenCalled();
      });
    });

    describe('when the user cannot list secrets', () => {
      beforeEach(() => {
        run.value = mockRun({ items: [] });
        hasNoReadAccess.value = true;
        createComponent({ query: { step: '3' } });
      });

      it('redirects to the secrets list', () => {
        expect(mockRouter.replace).toHaveBeenCalledWith({ name: 'index' });
      });
    });
  });

  describe('with GitLab Duo on the review step', () => {
    const loadReview = async (duoAvailable, jobNames = ['deploy']) => {
      const nodes = [mockCandidate({ id: 9, key: 'API_KEY', jobNames })];
      candidatesHandler.mockResolvedValue(
        mockMigrationResponse(mockMigration({ duoAvailable, nodes })),
      );
      await loadComponent();
      findSelectStep().vm.$emit('select', [gid(9)]);
      await goToReview();
    };

    it.each([true, false])(
      'starts with GitLab Duo only if the user chooses it (%s)',
      async (choice) => {
        await loadReview(true);
        wrapper.findComponent(UpdateJobsWithDuoCard).vm.$emit('change', choice);
        await nextTick();
        findCreateButton().vm.$emit('click');
        await nextTick();

        expect(startWithDuoHandler).toHaveBeenCalledTimes(choice ? 1 : 0);
        expect(startHandler).toHaveBeenCalledTimes(choice ? 0 : 1);
      },
    );

    it.each([false, null])('hides the card without GitLab Duo (%s)', async (duoAvailable) => {
      await loadReview(duoAvailable);

      expect(wrapper.findComponent(UpdateJobsWithDuoCard).exists()).toBe(false);
    });

    it.each`
      jobNames | isShown  | reason
      ${[]}    | ${false} | ${'no job uses the selected variables'}
      ${null}  | ${true}  | ${'the jobs are unknown'}
    `('shows the card: $isShown, if $reason', async ({ jobNames, isShown }) => {
      await loadReview(true, jobNames);

      expect(wrapper.findComponent(UpdateJobsWithDuoCard).exists()).toBe(isShown);
    });

    describe('when the import starts with GitLab Duo', () => {
      const itemId = 'gid://gitlab/SecretsManagement::CiVariablesMigration::Item/3';

      beforeEach(async () => {
        mockRouter.replace.mockImplementation(({ query }) => {
          if (query) route.query = query;
        });
        await loadReview(true);
        wrapper.findComponent(UpdateJobsWithDuoCard).vm.$emit('change', true);
        await nextTick();
        findCreateButton().vm.$emit('click');
        await apollo.resolveMutation(startWithDuoMutation);
        run.value = mockRun({ state: 'FINISHED', items: [] });
        await nextTick();
      });

      it('expects the first GitLab Duo session', () => {
        expect(wrapper.findComponent(DuoSessions).props('isExpected')).toBe(true);
      });

      it('also updates the jobs of a retried secret before a session exists', async () => {
        startWithDuoHandler.mockClear();
        findCreateStep().vm.$emit('retry', { id: itemId });
        await apollo.resolveMutation(startWithDuoMutation);

        expect(startWithDuoHandler).toHaveBeenCalledWith({
          fullPath: 'path/to/project',
          variables: [],
          retryItemIds: [itemId],
        });
        expect(startHandler).not.toHaveBeenCalled();
      });
    });
  });

  describe('when a failed secret is retried', () => {
    const itemId = 'gid://gitlab/SecretsManagement::CiVariablesMigration::Item/3';

    const retry = async () => {
      findCreateStep().vm.$emit('retry', { id: itemId });
      await apollo.resolveMutation(startMutation);
    };

    beforeEach(() => {
      run.value = mockRun({ state: 'FINISHED', items: [] });
      createComponent({ query: { step: '3' } });
    });

    it('creates the secret again in the same run', async () => {
      await retry();

      expect(startHandler).toHaveBeenCalledWith({
        fullPath: 'path/to/project',
        variables: [],
        retryItemIds: [itemId],
      });
      expect(wrapper.emitted('ci-variables-migration-started')).toHaveLength(1);
    });

    describe('when the run has GitLab Duo sessions', () => {
      it('also updates the jobs of the secret', async () => {
        wrapper.findComponent(DuoSessions).vm.$emit('has-sessions', true);
        findCreateStep().vm.$emit('retry', { id: itemId });
        await apollo.resolveMutation(startWithDuoMutation);

        expect(startWithDuoHandler).toHaveBeenCalledWith({
          fullPath: 'path/to/project',
          variables: [],
          retryItemIds: [itemId],
        });
        expect(startHandler).not.toHaveBeenCalled();
      });
    });

    it.each([true, false])(
      'tells Retry and Try again whether the user can create secrets (%s)',
      async (value) => {
        canCreateSecret.value = value;
        await nextTick();

        expect(findCreateStep().props('canCreateSecret')).toBe(value);
        expect(wrapper.findComponent(DuoSessions).props('canCreateSecret')).toBe(value);
      },
    );

    it('hides Retry until the app reloads the run', async () => {
      findCreateStep().vm.$emit('retry', { id: itemId });
      await nextTick();

      expect(findCreateStep().props('isRetrying')).toBe(true);

      await apollo.resolveMutation(startMutation);
      run.value = mockRun({ state: 'RUNNING', items: [] });
      await nextTick();

      expect(findCreateStep().props('isRetrying')).toBe(false);
    });

    it('explains why the secret was not retried', async () => {
      startHandler.mockResolvedValue(
        mockStartResponse({ run: null, errors: ['Server text'], errorReason: 'INVALID_ITEMS' }),
      );
      await retry();

      expect(createAlert).toHaveBeenCalledWith({
        message:
          "This secret can't be retried because it was deleted or didn't fail. Reload the page and try again.",
        captureError: false,
      });
      expect(wrapper.emitted('ci-variables-migration-started')).toBeUndefined();
      expect(findCreateStep().props('isRetrying')).toBe(false);
    });

    describe('when the project has no room for the secret', () => {
      it('asks to delete secrets', async () => {
        startHandler.mockResolvedValue(
          mockStartResponse({ run: null, errorReason: 'SECRETS_LIMIT_EXCEEDED' }),
        );
        await retry();

        expect(createAlert).toHaveBeenCalledWith({
          message:
            "This project has reached its secrets limit. Delete secrets you don't need, then retry.",
          captureError: false,
        });
      });
    });
  });

  describe('when the user cannot migrate', () => {
    beforeEach(async () => {
      candidatesHandler.mockResolvedValue(mockMigrationResponse(null));
      await loadComponent();
    });

    it('redirects to the secrets list', () => {
      expect(mockRouter.replace).toHaveBeenCalledWith({ name: 'index' });
    });
  });

  describe('when the user opens the URL without import access', () => {
    describe.each`
      description                         | statusValue                           | canCreate    | noReadAccess
      ${'Secrets Manager is not active'}  | ${SECRET_MANAGER_STATUS_PROVISIONING} | ${true}      | ${false}
      ${'the user cannot create secrets'} | ${SECRET_MANAGER_STATUS_ACTIVE}       | ${false}     | ${false}
      ${'the user cannot list secrets'}   | ${SECRET_MANAGER_STATUS_ACTIVE}       | ${true}      | ${true}
      ${'the status has not loaded'}      | ${undefined}                          | ${true}      | ${false}
      ${'the create ability is missing'}  | ${SECRET_MANAGER_STATUS_ACTIVE}       | ${undefined} | ${false}
    `('because $description', ({ statusValue, canCreate, noReadAccess }) => {
      beforeEach(() => {
        status.value = statusValue;
        canCreateSecret.value = canCreate;
        hasNoReadAccess.value = noReadAccess;
        createComponent();
      });

      it('redirects to the secrets list without querying', () => {
        expect(mockRouter.replace).toHaveBeenCalledWith({ name: 'index' });
        expect(candidatesHandler).not.toHaveBeenCalled();
      });
    });
  });

  describe('in a group', () => {
    beforeEach(() => {
      createComponent({ context: ENTITY_GROUP });
    });

    it('redirects to the secrets list without querying', () => {
      expect(mockRouter.replace).toHaveBeenCalledWith({ name: 'index' });
      expect(candidatesHandler).not.toHaveBeenCalled();
      expect(wrapper.findComponent(DuoSessions).exists()).toBe(false);
    });
  });

  describe('when the variables fail to load', () => {
    beforeEach(async () => {
      createComponent();
      await apollo.rejectQuery(getCandidatesQuery, new Error('GraphQL error'));
    });

    it('shows an alert and reports the error', () => {
      expect(createAlert).toHaveBeenCalledWith({
        message: 'Could not load your CI/CD variables. Reload the page to try again.',
        captureError: true,
        error: expect.any(Error),
      });
    });
  });
});
