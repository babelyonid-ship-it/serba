import { nextTick } from 'vue';
import { GlAlert, GlSkeletonLoader } from '@gitlab/ui';
import MockAdapter from 'axios-mock-adapter';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import axios from '~/lib/utils/axios_utils';
import waitForPromises from 'helpers/wait_for_promises';
import LooseForeignKeysBacklogCheckerApp from '~/admin/database_diagnostics/components/loose_foreign_keys_backlog_checker_app.vue';
import LfkBacklogResults from '~/admin/database_diagnostics/components/lfk_backlog_results.vue';
import { lfkBacklogResults, lfkFreshBacklogResults, lfkNoBacklogResults } from '../mock_data';

describe('LooseForeignKeysBacklogCheckerApp component', () => {
  let wrapper;
  let mockAxios;

  const findTitle = () => wrapper.findByTestId('title');
  const findRunButton = () => wrapper.findComponentByTestId('run-diagnostics-button');
  const findSkeletonLoader = () => wrapper.findComponent(GlSkeletonLoader);
  const findErrorAlert = () => wrapper.findByTestId('error-alert');
  const findLastRun = () => wrapper.findByTestId('last-run');
  const findResults = () => wrapper.findAllComponents(LfkBacklogResults);

  const runLfkBacklogCheckUrl = '/admin/database_diagnostics/run_lfk_backlog_check.json';
  const lfkBacklogCheckResultsUrl = '/admin/database_diagnostics/lfk_backlog_check_results.json';

  const createComponent = () => {
    wrapper = shallowMountExtended(LooseForeignKeysBacklogCheckerApp, {
      provide: {
        runLfkBacklogCheckUrl,
        lfkBacklogCheckResultsUrl,
      },
    });
  };

  const clickRunDiagnosticsButton = async () => {
    findRunButton().vm.$emit('click');
    await nextTick();
  };

  beforeEach(() => {
    jest.useFakeTimers();
    mockAxios = new MockAdapter(axios);
  });

  afterEach(() => {
    mockAxios.restore();
    jest.clearAllTimers();
  });

  describe('initial state', () => {
    beforeEach(() => {
      mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(404);
      createComponent();
    });

    it('shows a loading indicator initially', () => {
      expect(findSkeletonLoader().exists()).toBe(true);
    });

    it('renders the title and description', () => {
      expect(findTitle().text()).toBe('Loose foreign keys cleanup backlog');
      expect(wrapper.text()).toContain('can eventually break database migrations');
    });

    it('enables the run button after loading completes', async () => {
      expect(findRunButton().props('disabled')).toBe(true);

      await waitForPromises();

      expect(findRunButton().props('disabled')).toBe(false);
    });
  });

  describe('with a backlog', () => {
    beforeEach(async () => {
      mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(200, lfkBacklogResults);
      createComponent();
      await waitForPromises();
    });

    it('renders a results component per connection', () => {
      const results = findResults();
      expect(results).toHaveLength(2);
      expect(results.at(0).props('connectionName')).toBe('main');
      expect(results.at(1).props('connectionName')).toBe('ci');
    });

    it('passes each connection its backlog', () => {
      const results = findResults();
      expect(results.at(0).props('backlog')).toEqual(lfkBacklogResults.connections.main);
      expect(results.at(1).props('backlog')).toEqual(lfkBacklogResults.connections.ci);
    });

    it("passes each connection the worst severity of its database's findings", () => {
      const results = findResults();
      expect(results.at(0).props('severity')).toBe('warning');
      expect(results.at(1).props('severity')).toBeNull();
    });

    it('displays the last run timestamp', () => {
      expect(findLastRun().text()).toMatchInterpolatedText('Last checked: Jul 23, 2025, 10:00 AM');
    });

    it('shows the stale tables of a database in one alert', () => {
      const alerts = wrapper.findAllComponentsByTestId('lfk-finding-lfk_backlog_stale');

      expect(alerts.wrappers.map((alert) => alert.text())).toEqual([
        'Cleanup of records deleted from public.projects and public.users on the main database is more than a day behind. Before you upgrade, contact GitLab Support.',
      ]);
      expect(alerts.at(0).props('variant')).toBe('warning');
    });
  });

  describe('with a stale finding per table from the previous version', () => {
    beforeEach(async () => {
      mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(200, {
        ...lfkBacklogResults,
        findings: [
          {
            severity: 'warning',
            code: 'lfk_backlog_stale',
            database: 'main',
            parent_table: 'public.projects',
          },
        ],
      });
      createComponent();
      await waitForPromises();
    });

    it('names the table in the alert', () => {
      expect(wrapper.findComponentByTestId('lfk-finding-lfk_backlog_stale').text()).toBe(
        'Cleanup of records deleted from public.projects on the main database is more than a day behind. Before you upgrade, contact GitLab Support.',
      );
    });
  });

  describe('with an incomplete result', () => {
    const incompleteFinding = {
      severity: 'warning',
      code: 'lfk_backlog_incomplete',
      database: 'main',
    };

    beforeEach(async () => {
      mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(200, {
        ...lfkFreshBacklogResults,
        findings: [incompleteFinding],
        severity: 'warning',
        counts: { warning: 1 },
      });
      createComponent();
      await waitForPromises();
    });

    it('passes the warning to the connection whose backlog has no stale table', () => {
      expect(findResults().at(0).props('severity')).toBe('warning');
    });

    it('says that the result of the database is incomplete', () => {
      expect(wrapper.findComponentByTestId('lfk-finding-lfk_backlog_incomplete').text()).toBe(
        'Some backlog queries on the main database timed out, so the result for this database is incomplete. Run the check again. If the queries keep timing out, contact GitLab Support.',
      );
    });
  });

  describe('with a finding code that has no message', () => {
    beforeEach(async () => {
      mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(200, {
        ...lfkFreshBacklogResults,
        findings: [{ severity: 'warning', code: 'lfk_backlog_later', database: 'main' }],
      });
      createComponent();
      await waitForPromises();
    });

    it('shows the code', () => {
      expect(wrapper.findComponentByTestId('lfk-finding-lfk_backlog_later').text()).toBe(
        'lfk_backlog_later',
      );
    });
  });

  describe('with a result that has no findings', () => {
    beforeEach(async () => {
      const { metadata, connections } = lfkBacklogResults;

      mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(200, { metadata, connections });
      createComponent();
      await waitForPromises();
    });

    it('shows the backlog with no severity and no finding alerts', () => {
      expect(findResults().at(0).props('severity')).toBeNull();
      expect(wrapper.findAllComponents(GlAlert)).toHaveLength(0);
    });
  });

  describe('with no backlog', () => {
    beforeEach(async () => {
      mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(200, lfkNoBacklogResults);
      createComponent();
      await waitForPromises();
    });

    it('still renders a results component for the connection', () => {
      const results = findResults();
      expect(results).toHaveLength(1);
      expect(results.at(0).props('backlog')).toEqual([]);
    });

    it('shows no finding alerts', () => {
      expect(wrapper.findAllComponents(GlAlert)).toHaveLength(0);
    });
  });

  describe('running diagnostics', () => {
    beforeEach(async () => {
      mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(404);
      mockAxios.onPost(runLfkBacklogCheckUrl).reply(200);
      createComponent();
      await waitForPromises();
    });

    describe('when the button is clicked', () => {
      beforeEach(async () => {
        await clickRunDiagnosticsButton();
        await waitForPromises();
      });

      it('posts to the run URL and shows loading', () => {
        expect(mockAxios.history.post).toHaveLength(1);
        expect(mockAxios.history.post[0].url).toBe(runLfkBacklogCheckUrl);
        expect(findSkeletonLoader().exists()).toBe(true);
      });
    });

    it('updates the view once results become available', async () => {
      await clickRunDiagnosticsButton();
      await waitForPromises();

      mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(200, lfkBacklogResults);

      jest.runOnlyPendingTimers();
      await waitForPromises();

      expect(findSkeletonLoader().exists()).toBe(false);
      expect(findResults()).toHaveLength(2);
    });
  });

  describe('when a run replaces an earlier result', () => {
    const withJobId = (results, jobId) => ({
      ...results,
      metadata: { ...results.metadata, job_id: jobId },
    });
    const earlierResult = withJobId(lfkBacklogResults, 'earlier-job');
    const freshResult = withJobId(lfkNoBacklogResults, 'new-job');

    beforeEach(async () => {
      mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(200, earlierResult);
      mockAxios
        .onPost(runLfkBacklogCheckUrl)
        .reply(200, { status: 'scheduled', job_id: 'new-job' });
      createComponent();
      await waitForPromises();
    });

    it('keeps polling while the cache holds the earlier result', async () => {
      expect(findResults().at(0).props('backlog')).toEqual(earlierResult.connections.main);

      await clickRunDiagnosticsButton();
      await waitForPromises();

      expect(findSkeletonLoader().exists()).toBe(true);

      mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(200, freshResult);
      jest.runOnlyPendingTimers();
      await waitForPromises();

      expect(findSkeletonLoader().exists()).toBe(false);
      expect(findResults().at(0).props('backlog')).toEqual(freshResult.connections.main);
    });

    it('gives each run its own retry budget', async () => {
      const runUntilResult = async (jobId, stalePolls) => {
        mockAxios.onPost(runLfkBacklogCheckUrl).reply(200, { status: 'scheduled', job_id: jobId });
        await clickRunDiagnosticsButton();
        await waitForPromises();

        // The click made the first stale poll.
        await [...Array(stalePolls - 1)].reduce(async (promise) => {
          await promise;
          jest.runOnlyPendingTimers();
          await waitForPromises();
        }, Promise.resolve());

        mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(200, withJobId(freshResult, jobId));
        jest.runOnlyPendingTimers();
        await waitForPromises();
      };

      // The first run spends its whole budget on the earlier result, and the second
      // run then polls the first run's result.
      await runUntilResult('new-job', 60);
      await runUntilResult('later-job', 1);

      expect(findErrorAlert().exists()).toBe(false);
      expect(findSkeletonLoader().exists()).toBe(false);
    });

    describe('when the run joins a run that is already queued', () => {
      const queuedResult = withJobId(freshResult, 'queued-job');

      const runJoiningQueuedRun = async (previousJobId) => {
        mockAxios
          .onPost(runLfkBacklogCheckUrl)
          .reply(200, { status: 'already_scheduled', previous_job_id: previousJobId });
        await clickRunDiagnosticsButton();
        await waitForPromises();
      };

      const pollQueuedResult = async () => {
        mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(200, queuedResult);
        jest.runOnlyPendingTimers();
        await waitForPromises();
      };

      it('keeps polling until another job replaces the cached result', async () => {
        await runJoiningQueuedRun('earlier-job');

        expect(findSkeletonLoader().exists()).toBe(true);

        await pollQueuedResult();

        expect(findSkeletonLoader().exists()).toBe(false);
        expect(findResults().at(0).props('backlog')).toEqual(queuedResult.connections.main);
      });

      it('keeps polling past a newer result that the page did not show', async () => {
        mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(200, withJobId(freshResult, 'other-job'));

        await runJoiningQueuedRun('other-job');

        expect(findSkeletonLoader().exists()).toBe(true);

        await pollQueuedResult();

        expect(findSkeletonLoader().exists()).toBe(false);
        expect(findResults().at(0).props('backlog')).toEqual(queuedResult.connections.main);
      });
    });

    it('takes a result without a job ID, which an earlier worker wrote', async () => {
      mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(200, lfkNoBacklogResults);

      await clickRunDiagnosticsButton();
      await waitForPromises();

      expect(findSkeletonLoader().exists()).toBe(false);
      expect(
        mockAxios.history.get.filter((req) => req.url === lfkBacklogCheckResultsUrl),
      ).toHaveLength(2);
    });
  });

  describe('error handling', () => {
    describe('when the results request fails', () => {
      beforeEach(async () => {
        mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(500, { error: 'Internal server error' });
        createComponent();
        await waitForPromises();
      });

      it('displays an error alert', () => {
        expect(findErrorAlert().text()).toBe('Internal server error');
      });
    });

    describe('when starting diagnostics fails', () => {
      beforeEach(async () => {
        mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(404);
        mockAxios.onPost(runLfkBacklogCheckUrl).reply(503, {
          error: 'Loose foreign keys backlog diagnostic is not enabled',
        });
        createComponent();
        await waitForPromises();
        await clickRunDiagnosticsButton();
        await waitForPromises();
      });

      it('displays the server error message', () => {
        expect(findErrorAlert().text()).toBe(
          'Loose foreign keys backlog diagnostic is not enabled',
        );
      });
    });

    describe('when the worker cached an error result', () => {
      beforeEach(async () => {
        mockAxios.onGet(lfkBacklogCheckResultsUrl).reply(200, {
          error: true,
          message: 'PG::QueryCanceled: canceling statement due to statement timeout',
          metadata: { last_run_at: '2025-07-23T10:00:00Z' },
        });
        createComponent();
        await waitForPromises();
      });

      it('surfaces the message', () => {
        expect(findErrorAlert().text()).toBe(
          'PG::QueryCanceled: canceling statement due to statement timeout',
        );
        expect(findResults()).toHaveLength(0);
      });
    });
  });
});
