import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import MockAdapter from 'axios-mock-adapter';
import axios from '~/lib/utils/axios_utils';
import { HTTP_STATUS_INTERNAL_SERVER_ERROR, HTTP_STATUS_OK } from '~/lib/utils/http_status';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { visitUrl } from '~/lib/utils/url_utility';
import lifecycleUpdateMutation from 'ee/groups/settings/work_items/custom_status/graphql/lifecycle_update.mutation.graphql';
import getDapFactoryConfigurationQuery from 'ee/ai/duo_agents_platform/graphql/queries/get_dap_factory_configuration.query.graphql';
import getDapFactoryFlowsQuery from 'ee/ai/duo_agents_platform/graphql/queries/get_dap_factory_flows.query.graphql';
import getDapFactoryStatusesQuery from 'ee/ai/duo_agents_platform/graphql/queries/get_dap_factory_statuses.query.graphql';
import validateDapFactoryConfigurationQuery from 'ee/ai/duo_agents_platform/graphql/queries/validate_dap_factory_configuration.query.graphql';
import commitDapFactoryConfigurationMutation from 'ee/ai/duo_agents_platform/graphql/mutations/commit_dap_factory_configuration.mutation.graphql';
import SoftwareFactoryPage from 'ee/ai/duo_agents_platform/pages/software_factory/software_factory_page.vue';
import AutoReviewNotice from 'ee/ai/duo_agents_platform/pages/software_factory/components/auto_review_notice.vue';
import CommitModal from 'ee/ai/duo_agents_platform/pages/software_factory/components/commit_modal.vue';
import CreateStatusModal from 'ee/ai/duo_agents_platform/pages/software_factory/components/create_status_modal.vue';
import StageCard from 'ee/ai/duo_agents_platform/pages/software_factory/components/stage_card.vue';
import StageDrawer from 'ee/ai/duo_agents_platform/pages/software_factory/components/stage_drawer.vue';
import { mockCatalogFlows, validationMessage } from './mock_data';

jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  visitUrl: jest.fn(),
}));

Vue.use(VueApollo);

const exampleConfiguration = `schema: 2
name: "Project XYZ"

# Read by the flows of the factory, and by Sync.
status:
  triage: Start
  plan: Planning breakdown
  build: In dev
  review: In review
  ship: Done

stages:
  triage:
    enabled: true
    flow: 412
  plan:
    enabled: true
    flow: 413
  build:
    enabled: true
    flow: 414
    mark_merge_requests_ready: true
  review:
    enabled: true
    max_fix_runs: 3
  ship:
    enabled: true
    manual: true
`;

const PROJECT_PATH = 'group/project';
const PROJECT_ID = 7;
const DEFAULT_BRANCH = 'main';
const PROJECT_GID = 'gid://gitlab/Project/7';
const LIFECYCLE_ID = 'gid://gitlab/WorkItems::Statuses::Custom::Lifecycle/1';
const STALE_ERROR = 'The file has changed since you started editing it: .gitlab-dap-factory.yml';

const statusNode = (id, name) => ({
  id: `gid://gitlab/WorkItems::Statuses::Custom::Status/${id}`,
  name,
  color: '#1f75cb',
  description: '',
  category: 'in_progress',
  __typename: 'WorkItemStatus',
});

const STATUSES = ['Start', 'Planning breakdown', 'In dev', 'In review', 'Done'].map((name, index) =>
  statusNode(index + 1, name),
);

const autoReviewOn = {
  available: true,
  enabled: true,
  decisionsAvailable: true,
  decisionsEnabled: true,
  decisionsLocked: false,
  locked: false,
  __typename: 'DapFactoryAutoReview',
};
const autoReviewOff = { ...autoReviewOn, enabled: false };
const decisionsOff = { ...autoReviewOn, decisionsEnabled: false };

const configurationResponse = (configuration = {}, adminProject = true) => ({
  data: {
    project: {
      id: PROJECT_GID,
      userPermissions: { adminProject, __typename: 'ProjectPermissions' },
      dapFactoryConfiguration:
        configuration === null
          ? null
          : {
              path: '.gitlab-dap-factory.yml',
              defaultBranch: DEFAULT_BRANCH,
              lastCommitId: 'c0ffee',
              exists: true,
              content: exampleConfiguration,
              errors: [],
              warnings: [],
              autoReview: autoReviewOn,
              __typename: 'DapFactoryConfiguration',
              ...configuration,
            },
      __typename: 'Project',
    },
  },
});

const validationResponse = ({ errors = [], warnings = [] } = {}) => ({
  data: {
    project: {
      id: PROJECT_GID,
      dapFactoryConfigurationValidation: {
        valid: errors.length === 0,
        errors,
        warnings,
        __typename: 'DapFactoryValidationResult',
      },
      __typename: 'Project',
    },
  },
});

const flowsResponse = () => ({
  data: {
    project: {
      id: PROJECT_GID,
      aiCatalogItems: {
        nodes: mockCatalogFlows.map(({ id, name, foundationalFlowReference }) => ({
          id: `gid://gitlab/Ai::Catalog::Item/${id}`,
          name,
          foundationalFlowReference,
          __typename: 'AiCatalogFlow',
        })),
        __typename: 'AiCatalogItemConnection',
      },
      __typename: 'Project',
    },
  },
});

const statusesResponse = () => ({
  data: {
    group: {
      id: 'gid://gitlab/Group/1',
      name: 'Group',
      fullPath: 'group',
      userPermissions: { adminWorkItemLifecycle: true, __typename: 'GroupPermissions' },
      lifecycles: {
        nodes: [
          {
            id: LIFECYCLE_ID,
            name: 'Default',
            defaultOpenStatus: { id: STATUSES[0].id, __typename: 'WorkItemStatus' },
            defaultClosedStatus: { id: STATUSES[4].id, __typename: 'WorkItemStatus' },
            defaultDuplicateStatus: { id: STATUSES[4].id, __typename: 'WorkItemStatus' },
            workItemTypes: [
              { id: 'gid://gitlab/WorkItems::Type/1', name: 'Issue', __typename: 'WorkItemType' },
            ],
            statuses: STATUSES,
            __typename: 'WorkItemLifecycle',
          },
        ],
        __typename: 'WorkItemLifecycleConnection',
      },
      __typename: 'Group',
    },
  },
});

const commitResponse = (errors = []) => ({
  data: {
    commitCreate: {
      commit: errors.length
        ? null
        : { id: 'gid://gitlab/Commit/1', sha: 'abc123', __typename: 'Commit' },
      errors,
      __typename: 'CommitCreatePayload',
    },
  },
});

const lifecycleUpdateResponse = (errors = []) => ({
  data: {
    lifecycleUpdate: { lifecycle: null, errors, __typename: 'LifecycleUpdatePayload' },
  },
});

describe('SoftwareFactoryPage', () => {
  let wrapper;
  let axiosMock;
  let commitHandler;
  let validationHandler;
  let lifecycleUpdateHandler;

  const createComponent = ({
    configuration = {},
    validation = {},
    adminProject = true,
    configurationHandler = jest
      .fn()
      .mockResolvedValue(configurationResponse(configuration, adminProject)),
    flowsHandler = jest.fn().mockResolvedValue(flowsResponse()),
    statusesHandler = jest.fn().mockResolvedValue(statusesResponse()),
  } = {}) => {
    commitHandler = jest.fn().mockResolvedValue(commitResponse());
    validationHandler = jest.fn().mockResolvedValue(validationResponse(validation));
    lifecycleUpdateHandler = jest.fn().mockResolvedValue(lifecycleUpdateResponse());

    wrapper = mountExtended(SoftwareFactoryPage, {
      apolloProvider: createMockApollo([
        [getDapFactoryConfigurationQuery, configurationHandler],
        [validateDapFactoryConfigurationQuery, validationHandler],
        [getDapFactoryFlowsQuery, flowsHandler],
        [getDapFactoryStatusesQuery, statusesHandler],
        [commitDapFactoryConfigurationMutation, commitHandler],
        [lifecycleUpdateMutation, lifecycleUpdateHandler],
      ]),
      provide: { projectPath: PROJECT_PATH, projectId: PROJECT_ID },
    });

    return waitForPromises();
  };

  const findCards = () => wrapper.findAllComponents(StageCard);
  const findCardFor = (stageName) =>
    findCards().wrappers.find((card) => card.props('stage').name === stageName);
  const findDrawer = () => wrapper.findComponent(StageDrawer);
  const findCommitModal = () => wrapper.findComponent(CommitModal);
  const findCreateStatusModal = () => wrapper.findComponent(CreateStatusModal);
  const findAutoReviewNotice = () => wrapper.findComponent(AutoReviewNotice);
  const findCommitButton = () => wrapper.findComponentByTestId('commit-button');
  const findMergeRequestButton = () => wrapper.findComponentByTestId('open-merge-request-button');
  const findByTestId = (testId) => wrapper.findByTestId(testId);

  const openDrawerFor = async (stageName) => {
    findCardFor(stageName).vm.$emit('select', stageName);
    await waitForPromises();
  };

  const runValidation = async () => {
    jest.advanceTimersByTime(500);
    await waitForPromises();
  };

  const editStage = async (stageName = 'build', changes = { status: 'In review' }) => {
    await openDrawerFor(stageName);
    findDrawer().vm.$emit('update-stage', changes);
    await runValidation();
  };

  const submitCommit = async ({ openMergeRequest = false, branch = '' } = {}) => {
    (openMergeRequest ? findMergeRequestButton() : findCommitButton()).vm.$emit('click');
    await nextTick();
    findCommitModal().vm.$emit('submit', { message: 'Update the factory', branch });
    await waitForPromises();
  };

  const createWithAutoReview = (autoReview, options = {}) =>
    createComponent({ configuration: { autoReview }, ...options });

  beforeEach(() => {
    window.gon.api_version = 'v4';
    axiosMock = new MockAdapter(axios);
  });

  afterEach(() => {
    axiosMock.restore();
  });

  describe('loading the configuration', () => {
    it('renders a card per stage, naming the flow each one runs', async () => {
      await createComponent();

      expect(findCards()).toHaveLength(6);
      expect(findCardFor('build').props('flowName')).toBe('Developer flow');
    });

    it('reports a configuration that cannot be loaded', async () => {
      await createComponent({ configurationHandler: jest.fn().mockRejectedValue(new Error()) });

      expect(findByTestId('load-error').text()).toBe(
        'The configuration could not be loaded. Refresh the page to try again.',
      );
      expect(findCards()).toHaveLength(0);
    });

    it('reports a project the software factory is not available for', async () => {
      await createComponent({ configuration: null });

      expect(findByTestId('unavailable').exists()).toBe(true);
      expect(findCards()).toHaveLength(0);
    });

    it('renders a file it cannot parse read-only, with a way to edit it in the repository', async () => {
      await createComponent({ configuration: { content: 'stages: [' } });

      expect(findByTestId('read-only-content').text()).toContain('stages: [');
      expect(findCards()).toHaveLength(0);
      expect(wrapper.findComponentByTestId('parse-error').props('primaryButtonLink')).toContain(
        '.gitlab-dap-factory.yml',
      );
    });

    it('renders a file too large to load read-only, with no way to save over it', async () => {
      await createComponent({
        configuration: {
          content: null,
          errors: [validationMessage(null, 'The file must be 64 KiB or smaller.', 'too_large')],
        },
      });

      expect(wrapper.findComponentByTestId('too-large-error').props('primaryButtonLink')).toContain(
        '.gitlab-dap-factory.yml',
      );
      expect(findCards()).toHaveLength(0);
      expect(findCommitButton().exists()).toBe(false);
      expect(findMergeRequestButton().exists()).toBe(false);
      expect(findByTestId('discard-button').exists()).toBe(false);
      expect(findByTestId('new-file-alert').exists()).toBe(false);
      expect(findByTestId('parse-error').exists()).toBe(false);
    });

    it('names the default branch on the commit button without escaping it twice', async () => {
      await createComponent({ configuration: { defaultBranch: 'a&b' } });

      expect(findCommitButton().text()).toBe('Commit to a&b');
    });
  });

  describe('flow names', () => {
    it('does not call a flow unknown while the catalog is loading', async () => {
      await createComponent({ flowsHandler: jest.fn().mockReturnValue(new Promise(() => {})) });

      expect(findCardFor('build').props('flowName')).toBe('');
    });

    it('reports a catalog that cannot be loaded, without calling a flow unknown', async () => {
      await createComponent({ flowsHandler: jest.fn().mockRejectedValue(new Error('no flows')) });
      await openDrawerFor('build');

      expect(findByTestId('flows-error').exists()).toBe(true);
      expect(findCardFor('build').props('flowName')).toBe('');
      expect(wrapper.findComponentByTestId('flow-listbox').props('toggleText')).not.toContain(
        'Unknown flow',
      );
    });

    describe('when the catalog does not have the flow', () => {
      beforeEach(async () => {
        await createComponent({
          configuration: { content: exampleConfiguration.replace('flow: 414', 'flow: 999') },
        });
      });

      it('calls the flow unknown', () => {
        expect(findCardFor('build').props('flowName')).toBe('Unknown flow (999)');
      });
    });
  });

  it('reports statuses that cannot be loaded', async () => {
    await createComponent({ statusesHandler: jest.fn().mockRejectedValue(new Error()) });

    expect(findByTestId('statuses-error').exists()).toBe(true);
  });

  describe('validating as the author edits', () => {
    it('validates the edited configuration once the author pauses', async () => {
      await createComponent();
      await editStage();

      expect(validationHandler).toHaveBeenLastCalledWith({
        fullPath: PROJECT_PATH,
        content: expect.stringContaining('build: In review'),
      });
    });

    // The global lodash mock runs `debounce` synchronously unless this timeout is set.
    describe('while the edit waits for its validation', () => {
      beforeEach(() => {
        global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = 500;
      });

      afterEach(() => {
        global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = undefined;
      });

      it('keeps Commit disabled until the edit has been validated', async () => {
        await createComponent();
        await openDrawerFor('build');
        findDrawer().vm.$emit('update-stage', { status: 'In review' });
        await nextTick();

        expect(findCommitButton().props('disabled')).toBe(true);

        await runValidation();

        expect(findCommitButton().props('disabled')).toBe(false);
      });

      describe('when the page is destroyed', () => {
        let pendingTimers;

        beforeEach(async () => {
          await createComponent();
          await openDrawerFor('build');
          findDrawer().vm.$emit('update-stage', { status: 'In review' });
          await nextTick();
          pendingTimers = jest.getTimerCount();
        });

        it('drops a pending validation', () => {
          wrapper.destroy();

          expect(jest.getTimerCount()).toBeLessThan(pendingTimers);
        });
      });
    });

    it('blocks a commit to the default branch while there are errors, but not a merge request', async () => {
      await createComponent({
        validation: { errors: [validationMessage('stages.build.flow', 'Not enabled')] },
      });
      await editStage();

      expect(findCommitButton().props('disabled')).toBe(true);
      expect(findMergeRequestButton().props('disabled')).toBe(false);
      expect(findCardFor('build').props('errorCount')).toBe(1);
      expect(findDrawer().props('errors')).toHaveLength(1);
      expect(findByTestId('general-errors').exists()).toBe(false);
    });

    // The drawer has no field for the `review` block, so filing these against the Review stage
    // would block a commit while showing the reason nowhere.
    it.each(['review', 'review.max_fix_runs'])(
      'shows an error under `%s` above the cards, not against the Review stage',
      async (path) => {
        await createComponent({
          validation: {
            errors: [validationMessage(path, 'max_fix_runs must be a number', 'invalid_review')],
          },
        });

        expect(findByTestId('general-errors').text()).toContain('max_fix_runs must be a number');
        expect(findCardFor('review').props('errorCount')).toBe(0);
      },
    );

    describe('when the configuration cannot be checked', () => {
      beforeEach(async () => {
        await createComponent();
        validationHandler.mockRejectedValue(new Error('the validation request failed'));
        await editStage();
      });

      it('blocks a commit to the default branch', () => {
        expect(findCommitButton().props('disabled')).toBe(true);
        expect(findMergeRequestButton().props('disabled')).toBe(false);
        expect(findByTestId('commit-button-wrapper').attributes('title')).toBe(
          'The configuration could not be checked. You can still open a merge request.',
        );
      });
    });

    describe('when only warnings are present', () => {
      beforeEach(async () => {
        await createComponent({
          validation: {
            warnings: [
              validationMessage('stages.build.checkpoint', 'Chaining is off', 'chaining_off'),
            ],
          },
        });
        await editStage();
      });

      it('keeps the commit available', () => {
        expect(findCommitButton().props('disabled')).toBe(false);
        expect(findByTestId('warnings').text()).toContain('Chaining is off');
      });
    });

    it('discards the edits', async () => {
      await createComponent();
      await editStage();

      wrapper.findComponentByTestId('discard-button').vm.$emit('click');
      await nextTick();

      expect(findCardFor('build').props('stage').status).toBe('In dev');
      expect(findCommitButton().props('disabled')).toBe(true);
    });
  });

  describe('committing', () => {
    it('commits to the default branch, sending the commit the file was read at', async () => {
      await createComponent();
      await editStage();
      await submitCommit();

      expect(commitHandler).toHaveBeenCalledWith(
        expect.objectContaining({
          action: 'UPDATE',
          branch: DEFAULT_BRANCH,
          lastCommitId: 'c0ffee',
          message: 'Update the factory',
        }),
      );
      expect(findByTestId('commit-success').exists()).toBe(true);
    });

    it('opens a merge request from a new branch', async () => {
      await createComponent();
      await editStage();
      await submitCommit({ openMergeRequest: true, branch: 'factory-edit' });

      expect(commitHandler).toHaveBeenCalledWith(
        expect.objectContaining({ branch: 'factory-edit', startBranch: DEFAULT_BRANCH }),
      );
      expect(visitUrl).toHaveBeenCalledWith(expect.stringContaining('factory-edit'));
    });

    describe('when the modal is submitted twice', () => {
      beforeEach(async () => {
        await createComponent();
        await editStage();
        findMergeRequestButton().vm.$emit('click');
        await nextTick();
      });

      it('does not commit twice', async () => {
        findCommitModal().vm.$emit('submit', { message: 'Update', branch: 'factory-edit' });
        findCommitModal().vm.$emit('submit', { message: 'Update', branch: 'factory-edit' });
        await waitForPromises();

        expect(commitHandler).toHaveBeenCalledTimes(1);
      });
    });

    describe('when the author kept editing', () => {
      let resolveCommit;

      beforeEach(async () => {
        await createComponent();
        commitHandler.mockReturnValueOnce(
          new Promise((resolve) => {
            resolveCommit = resolve;
          }),
        );
        await editStage();
        await submitCommit();
      });

      it('commits the next edit against its own commit', async () => {
        findDrawer().vm.$emit('update-stage', { status: 'Done' });
        resolveCommit(commitResponse());
        await waitForPromises();
        await runValidation();
        await submitCommit();

        expect(commitHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({
            lastCommitId: 'abc123',
            content: expect.stringContaining('build: Done'),
          }),
        );
      });
    });

    describe('when the project has no configuration file', () => {
      beforeEach(() =>
        createComponent({
          configurationHandler: jest
            .fn()
            .mockResolvedValueOnce(
              configurationResponse({ exists: false, content: null, lastCommitId: null }),
            )
            .mockRejectedValue(new Error('refetch failed')),
        }),
      );

      it('offers a template and creates the file', async () => {
        expect(findByTestId('new-file-alert').exists()).toBe(true);

        await submitCommit();

        expect(commitHandler).toHaveBeenCalledWith(expect.objectContaining({ action: 'CREATE' }));
      });

      describe('when the refetch fails', () => {
        it('updates the file it created', async () => {
          await submitCommit();
          await editStage();
          await submitCommit();

          expect(findByTestId('new-file-alert').exists()).toBe(false);
          expect(commitHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({ action: 'UPDATE', lastCommitId: 'abc123' }),
          );
        });
      });
    });

    it('reports a commit the server rejects', async () => {
      await createComponent();
      commitHandler.mockResolvedValue(commitResponse(['Branch is protected']));
      await editStage();
      await submitCommit();

      expect(findByTestId('save-error').text()).toContain('Branch is protected');
      expect(findByTestId('stale-alert').exists()).toBe(false);
    });

    it('reports a failed commit request without its raw error', async () => {
      await createComponent();
      commitHandler.mockRejectedValue(new Error('Network error: 500'));
      await editStage();
      await submitCommit();

      expect(findByTestId('save-error').text()).toContain('Your changes could not be committed.');
      expect(findByTestId('save-error').text()).not.toContain('Network error');
    });

    describe('when the file changed under the author', () => {
      it('offers a reload', async () => {
        await createComponent();
        commitHandler.mockResolvedValue(commitResponse([STALE_ERROR]));
        await editStage();
        await submitCommit();

        expect(findByTestId('stale-alert').exists()).toBe(true);
        expect(findByTestId('save-error').exists()).toBe(false);
      });

      it('commits against the reloaded file after a reload', async () => {
        await createComponent({
          configurationHandler: jest
            .fn()
            .mockResolvedValueOnce(configurationResponse())
            .mockResolvedValue(configurationResponse({ lastCommitId: 'beef' })),
        });
        commitHandler.mockResolvedValueOnce(commitResponse([STALE_ERROR]));
        await editStage();
        await submitCommit();

        wrapper.findComponentByTestId('stale-alert').vm.$emit('primary-action');
        await waitForPromises();
        await editStage();
        await submitCommit();

        expect(commitHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({ lastCommitId: 'beef' }),
        );
      });

      describe('when the reload fails', () => {
        beforeEach(async () => {
          await createComponent({
            configurationHandler: jest
              .fn()
              .mockResolvedValueOnce(configurationResponse())
              .mockRejectedValue(new Error('reload failed')),
          });
          commitHandler.mockResolvedValue(commitResponse([STALE_ERROR]));
          await editStage();
          await submitCommit();
        });

        it('keeps the edits and the reload', async () => {
          wrapper.findComponentByTestId('stale-alert').vm.$emit('primary-action');
          await waitForPromises();

          expect(findByTestId('stale-alert').text()).toContain(
            'The configuration could not be reloaded. Try again.',
          );
          expect(findByTestId('save-error').exists()).toBe(false);
          expect(findCardFor('build').props('stage').status).toBe('In review');
        });
      });
    });
  });

  describe('the stage drawer', () => {
    const stageFor = (stageName) => findCardFor(stageName).props('stage');

    const toggleStage = async (stageName, payload) => {
      await openDrawerFor(stageName);
      findDrawer().vm.$emit('toggle-enabled', payload);
      await nextTick();
    };

    beforeEach(async () => {
      await createComponent();
    });

    it('passes the next enabled stage, skipping one that is not enabled', async () => {
      await openDrawerFor('build');

      expect(findDrawer().props('nextStage').name).toBe('review');
    });

    // The validator rejects a status shared with any stage that runs a flow, Review included.
    it.each`
      stageName   | used
      ${'ship'}   | ${{ start: 'Triage', 'planning breakdown': 'Plan', 'in dev': 'Build', 'in review': 'Review' }}
      ${'review'} | ${{ start: 'Triage', 'planning breakdown': 'Plan', 'in dev': 'Build', done: 'Ship' }}
    `('marks the statuses $stageName cannot share as used', async ({ stageName, used }) => {
      await openDrawerFor(stageName);

      expect(findDrawer().props('usedStatuses')).toEqual(used);
    });

    it('writes the manual and checkpoint settings the drawer sends', async () => {
      await editStage('plan', { checkpoint: true });
      await editStage('build', { manual: true, flow: null, mark_merge_requests_ready: null });

      expect(stageFor('plan')).toMatchObject({ manual: false, checkpoint: true });
      expect(stageFor('build')).toMatchObject({ manual: true, flow: null });
    });

    it('turns a stage off, keeping its status', async () => {
      await toggleStage('plan', { enabled: false });

      expect(stageFor('plan')).toMatchObject({ enabled: false, status: 'Planning breakdown' });
    });

    it('turns a stage on with its settings and the first free status', async () => {
      await toggleStage('plan', { enabled: false });
      await toggleStage('verify', { enabled: true, settings: { manual: true } });

      expect(stageFor('verify')).toMatchObject({
        enabled: true,
        manual: true,
        status: 'Planning breakdown',
      });
    });

    it('turns a stage back on with the status it kept', async () => {
      await toggleStage('ship', { enabled: false });
      await toggleStage('ship', { enabled: true, settings: { manual: true } });

      expect(stageFor('ship')).toMatchObject({ enabled: true, status: 'Done' });
    });

    it('gives a stage a free status if another stage has taken the one it kept', async () => {
      await toggleStage('build', { enabled: false });
      await editStage('review', { status: 'In dev' });
      await toggleStage('build', { enabled: true });

      expect(stageFor('build')).toMatchObject({ enabled: true, status: 'In review' });
    });
  });

  describe('automatic reviews', () => {
    describe('when automatic reviews are off', () => {
      beforeEach(async () => {
        await createWithAutoReview(autoReviewOff);
      });

      it('warns on the Review card', () => {
        expect(findCardFor('review').props('warning')).toBe(
          'Will not start: automatic reviews are off',
        );
        expect(findCardFor('build').props('warning')).toBe('');
      });
    });

    describe('when the Review stage is not enabled', () => {
      beforeEach(async () => {
        await createWithAutoReview(autoReviewOff, {
          configuration: {
            autoReview: autoReviewOff,
            content: exampleConfiguration.replace(
              '  review:\n    enabled: true\n',
              '  review:\n    enabled: false\n',
            ),
          },
        });
      });

      it('does not show the notice', () => {
        expect(findCardFor('review').props('stage').enabled).toBe(false);
        expect(findAutoReviewNotice().exists()).toBe(false);
      });
    });

    it('lets the notice offer the settings only to someone who can change them', async () => {
      await createWithAutoReview(autoReviewOff, { adminProject: false });

      expect(findAutoReviewNotice().props('autoReview').canUpdate).toBe(false);
    });

    it.each`
      setting                            | autoReview       | event                   | attributes
      ${'automatic reviews'}             | ${autoReviewOff} | ${'enable-auto-review'} | ${{ auto_duo_code_review_enabled: true }}
      ${'approvals and change requests'} | ${decisionsOff}  | ${'enable-decisions'}   | ${{ duo_code_review_decisions_enabled: true }}
    `(
      'turns $setting on through the project settings',
      async ({ autoReview, event, attributes }) => {
        axiosMock.onPut(`/api/v4/projects/${PROJECT_ID}`).reply(HTTP_STATUS_OK, {});
        await createWithAutoReview(autoReview);

        findAutoReviewNotice().vm.$emit(event);
        await waitForPromises();

        expect(JSON.parse(axiosMock.history.put[0].data)).toEqual(attributes);
      },
    );

    it.each`
      setting                            | autoReview       | event                   | message
      ${'automatic reviews'}             | ${autoReviewOff} | ${'enable-auto-review'} | ${'Automatic reviews could not be turned on. Change the setting in the project settings instead.'}
      ${'approvals and change requests'} | ${decisionsOff}  | ${'enable-decisions'}   | ${'Approvals and change requests could not be turned on. Change the setting in the project settings instead.'}
    `('reports a failure to turn $setting on', async ({ autoReview, event, message }) => {
      axiosMock.onPut(`/api/v4/projects/${PROJECT_ID}`).reply(HTTP_STATUS_INTERNAL_SERVER_ERROR);
      await createWithAutoReview(autoReview);

      findAutoReviewNotice().vm.$emit(event);
      await waitForPromises();

      expect(findByTestId('auto-review-error').text()).toBe(message);
      expect(findAutoReviewNotice().props('saving')).toBe('');
    });

    describe('after turning automatic reviews on', () => {
      const createWithRefetch = (refetched) =>
        createComponent({
          configurationHandler: refetched(
            jest.fn().mockResolvedValueOnce(configurationResponse({ autoReview: autoReviewOff })),
          ),
        });

      const enableAutoReview = async () => {
        findAutoReviewNotice().vm.$emit('enable-auto-review');
        await waitForPromises();
      };

      beforeEach(() => {
        axiosMock.onPut(`/api/v4/projects/${PROJECT_ID}`).reply(HTTP_STATUS_OK, {});
      });

      it('drops the warning once the refetched configuration has them on', async () => {
        await createWithRefetch((handler) =>
          handler.mockResolvedValue(configurationResponse({ autoReview: autoReviewOn })),
        );
        await enableAutoReview();

        expect(findByTestId('auto-review-warning').exists()).toBe(false);
      });

      describe('when the project settings did not take the change', () => {
        beforeEach(async () => {
          await createWithRefetch((handler) =>
            handler.mockResolvedValue(configurationResponse({ autoReview: autoReviewOff })),
          );
        });

        it('keeps the warning', async () => {
          await enableAutoReview();

          expect(findByTestId('auto-review-warning').exists()).toBe(true);
        });
      });

      it('keeps the commit the edits started from', async () => {
        await createWithRefetch((handler) =>
          handler.mockResolvedValue(
            configurationResponse({ autoReview: autoReviewOff, lastCommitId: 'beef' }),
          ),
        );
        await editStage();
        await enableAutoReview();
        await submitCommit();

        expect(commitHandler).toHaveBeenCalledWith(
          expect.objectContaining({ lastCommitId: 'c0ffee' }),
        );
      });

      describe('when the refetch fails', () => {
        beforeEach(async () => {
          await createWithRefetch((handler) =>
            handler.mockRejectedValue(new Error('refetch failed')),
          );
          await editStage();
        });

        it('keeps the editor and its edits', async () => {
          await enableAutoReview();

          expect(findCards()).toHaveLength(6);
          expect(findByTestId('load-error').exists()).toBe(false);
          expect(findByTestId('auto-review-error').exists()).toBe(false);
        });
      });
    });
  });

  describe('creating a status', () => {
    const submitStatus = async () => {
      await openDrawerFor('verify');
      findDrawer().vm.$emit('create-status', 'Verifying');
      await nextTick();
      findCreateStatusModal().vm.$emit('submit', {
        name: 'Verifying',
        category: 'IN_PROGRESS',
        color: '#1f75cb',
        lifecycleId: LIFECYCLE_ID,
      });
      await waitForPromises();
    };

    it('adds the status to the end of the group lifecycle, keeping its defaults', async () => {
      await createComponent();
      await submitStatus();

      const { input } = lifecycleUpdateHandler.mock.calls[0][0];

      expect(input.statuses).toHaveLength(6);
      expect(input.statuses[0]).toMatchObject({ name: 'Start', category: 'IN_PROGRESS' });
      expect(input.statuses[5]).toEqual({
        name: 'Verifying',
        color: '#1f75cb',
        category: 'IN_PROGRESS',
        description: '',
      });
      expect(input).toMatchObject({
        namespacePath: 'group',
        id: LIFECYCLE_ID,
        defaultOpenStatusIndex: 0,
        defaultClosedStatusIndex: 4,
        defaultDuplicateStatusIndex: 4,
      });
    });

    it('gives the new status to the stage', async () => {
      await createComponent();
      await submitStatus();
      await runValidation();
      await submitCommit();

      expect(commitHandler).toHaveBeenCalledWith(
        expect.objectContaining({ content: expect.stringContaining('verify: Verifying') }),
      );
    });

    // Once the new status arrives, the name still in the form would read as a duplicate.
    it('closes the modal before the refetched statuses arrive', async () => {
      await createComponent({
        statusesHandler: jest
          .fn()
          .mockResolvedValueOnce(statusesResponse())
          .mockReturnValue(new Promise(() => {})),
      });
      await submitStatus();

      expect(findCreateStatusModal().props('visible')).toBe(false);
      expect(findCreateStatusModal().props('isSaving')).toBe(false);
    });

    describe('when the status cannot be created', () => {
      beforeEach(async () => {
        await createComponent();
        lifecycleUpdateHandler.mockResolvedValue(
          lifecycleUpdateResponse(['Name has already been taken']),
        );
      });

      it('keeps the modal open with the error', async () => {
        await submitStatus();

        expect(findCreateStatusModal().props('visible')).toBe(true);
        expect(findCreateStatusModal().props('error')).toBe('Name has already been taken');
      });
    });

    describe('when only the refetch fails', () => {
      beforeEach(async () => {
        await createComponent({
          statusesHandler: jest
            .fn()
            .mockResolvedValueOnce(statusesResponse())
            .mockRejectedValue(new Error('refetch failed')),
        });
      });

      it('does not report the statuses as missing', async () => {
        await submitStatus();

        expect(findByTestId('statuses-error').exists()).toBe(false);
      });
    });

    it('reports a failed request without its raw error', async () => {
      await createComponent();
      lifecycleUpdateHandler.mockRejectedValue(new Error('Network error: 500'));
      await submitStatus();

      expect(findCreateStatusModal().props('error')).toBe('The status could not be created.');
    });
  });
});
