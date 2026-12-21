import Vue, { nextTick } from 'vue';
import timezoneMock from 'timezone-mock';
import VueApollo from 'vue-apollo';
import VueRouter from 'vue-router';
import { GlButton, GlEmptyState, GlKeysetPagination, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import { groupCommitsByDay } from '~/projects/commits/utils/commit_grouping';
import CommitListApp from '~/projects/commits/components/commit_list_app.vue';
import CommitListRefSelector from '~/projects/commits/components/commit_list_ref_selector.vue';
import CommitListActions from '~/projects/commits/components/commit_list_actions.vue';
import CommitsMergeRequestButton from '~/projects/commits/components/commits_merge_request_button.vue';
import CommitListItem from '~/projects/commits/components/commit_list_item.vue';
import CommitFilteredSearch from '~/projects/commits/components/commit_filtered_search.vue';
import PageSizeSelector from '~/vue_shared/components/page_size_selector.vue';
import BaseLayout from '~/vue_shared/components/base_layout.vue';
import BaseLayoutSkeleton from '~/vue_shared/components/base_layout_skeleton.vue';
import IndexLayout from '~/vue_shared/components/index_layout.vue';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import commitsQuery from '~/projects/commits/graphql/queries/commits.query.graphql';
import { performanceMarkAndMeasure } from '~/performance/utils';
import {
  TOKEN_TYPE_COMMITTED_AFTER,
  TOKEN_TYPE_COMMITTED_BEFORE,
} from '~/vue_shared/components/filtered_search_bar/constants';
import {
  mockCommitsNodes,
  mockCommitsQueryResponse,
  mockCommitsQueryResponseWithNextPage,
  mockCommitsQueryResponseSecondPage,
  mockEmptyCommitsQueryResponse,
  mockCommitsWithNullNodeQueryResponse,
  mockCommitsWithSignaturesQueryResponse,
  mockSshSignature,
  mockX509Signature,
} from './mock_data';

Vue.use(VueApollo);
Vue.use(VueRouter);

jest.mock('~/alert');
jest.mock('~/performance/utils');
jest.mock('~/projects/commits/utils/commit_grouping');

describe('CommitListApp', () => {
  let wrapper;

  const { bindInternalEventDocument } = useMockInternalEventsTracking();

  const defaultProvide = {
    projectFullPath: 'gitlab-org/gitlab',
    escapedRef: 'main',
    refType: '',
  };

  const commitsQueryHandler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);

  const createRouter = (routeQuery = {}) => {
    const router = new VueRouter({
      mode: 'abstract',
      routes: [
        { path: '/', component: CommitListApp },
        { path: '/:ref/:path*', name: 'commitsAnyRef', component: CommitListApp },
      ],
    });

    router.push({ path: '/', query: routeQuery });

    return router;
  };

  const createComponent = (
    handler = commitsQueryHandler,
    routeQuery = {},
    { provide = {}, router, stubs = {} } = {},
  ) => {
    wrapper = shallowMountExtended(CommitListApp, {
      apolloProvider: createMockApollo([[commitsQuery, handler]]),
      provide: { ...defaultProvide, ...provide },
      router: router ?? createRouter(routeQuery),
      stubs: {
        IndexLayout,
        BaseLayout,
        PageHeading,
        ...stubs,
      },
    });
  };

  beforeEach(() => {
    window.performance.mark = jest.fn();
    window.performance.measure = jest.fn();
    window.performance.getEntriesByName = jest.fn().mockReturnValue([]);
    groupCommitsByDay.mockReturnValue([
      {
        day: '2025-06-23',
        isRepeatedDay: false,
        commits: [mockCommitsNodes[0], mockCommitsNodes[1]],
      },
      {
        day: '2025-06-21',
        isRepeatedDay: false,
        commits: [mockCommitsNodes[2]],
      },
    ]);
  });

  const findLoadingSkeleton = () => wrapper.findComponent(BaseLayoutSkeleton);
  const findCommitRefSelector = () => wrapper.findComponent(CommitListRefSelector);
  const findCommitActions = () => wrapper.findComponent(CommitListActions);
  const findCommitsMergeRequestButton = () => wrapper.findComponent(CommitsMergeRequestButton);
  const findCommitFilteredSearch = () => wrapper.findComponent(CommitFilteredSearch);
  const findDailyCommits = () => wrapper.findAllByTestId('daily-commits');
  const findTimeElements = () => wrapper.findAll('time');
  const findEmptyState = () => wrapper.find('p');
  const findFilteredEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findClearFiltersButton = () => findFilteredEmptyState().findComponent(GlButton);
  const findPagination = () => wrapper.findComponent(GlKeysetPagination);
  const findPageSizeSelector = () => wrapper.findComponent(PageSizeSelector);

  describe('when loading', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders loading skeleton', () => {
      expect(findLoadingSkeleton().exists()).toBe(true);
    });

    it('keeps the heading and filtered search instead of skeletons', () => {
      expect(wrapper.findByTestId('page-heading').text()).toBe('Commits');
      expect(findCommitFilteredSearch().exists()).toBe(true);
      expect(wrapper.findByTestId('base-layout-heading-skeleton').exists()).toBe(false);
      expect(wrapper.findByTestId('base-layout-description-skeleton').exists()).toBe(false);
    });

    it('does not render commits', () => {
      expect(findDailyCommits()).toHaveLength(0);
    });
  });

  describe('escapedRef decoding', () => {
    it('decodes percent-encoded escapedRef for the initial query', async () => {
      const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
      createComponent(handler, {}, { provide: { escapedRef: 'feature%2Fmy-branch' } });
      await waitForPromises();

      expect(handler).toHaveBeenCalledWith(
        expect.objectContaining({
          ref: 'feature/my-branch',
        }),
      );
    });
  });

  describe('agent sessions', () => {
    it.each`
      source               | provide                           | includeAgentSessions
      ${'the entry point'} | ${{ includeAgentSessions: true }} | ${true}
      ${'the default'}     | ${{}}                             | ${false}
    `(
      'sets includeAgentSessions to $includeAgentSessions from $source',
      async ({ provide, includeAgentSessions }) => {
        const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
        createComponent(handler, {}, { provide });
        await waitForPromises();

        expect(handler).toHaveBeenCalledWith(expect.objectContaining({ includeAgentSessions }));
      },
    );
  });

  describe('commit ref', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('renders the page title', () => {
      expect(wrapper.find('h1').text()).toBe('Commits');
    });

    it('renders the commit header component', () => {
      expect(findCommitRefSelector().exists()).toBe(true);
    });

    it('passes currentRef to the header component', () => {
      expect(findCommitRefSelector().props('currentRef')).toBe('main');
    });

    it('updates currentRef passed to header after ref change', async () => {
      findCommitRefSelector().vm.$emit('ref-change', 'develop');
      await waitForPromises();

      expect(findCommitRefSelector().props('currentRef')).toBe('develop');
    });

    describe('when the ref is a branch', () => {
      beforeEach(async () => {
        await wrapper.vm.$router.push({
          path: `/${encodeURIComponent('main')}/`,
          query: { ref_type: 'heads' },
        });
        await waitForPromises();
      });

      it('updates currentRefType passed to header after switching to a tag', async () => {
        expect(findCommitRefSelector().props('currentRefType')).toBe('heads');

        findCommitRefSelector().vm.$emit('ref-change', 'v1.0');
        await wrapper.vm.$router.push({
          path: `/${encodeURIComponent('v1.0')}/`,
          query: { ref_type: 'tags' },
        });
        await waitForPromises();

        expect(findCommitRefSelector().props('currentRefType')).toBe('tags');
      });
    });
  });

  describe('commit actions and filtered search', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('renders the commit actions component', () => {
      expect(findCommitActions().exists()).toBe(true);
    });

    it('renders the create merge request button with the current ref', () => {
      expect(findCommitsMergeRequestButton().props()).toMatchObject({
        currentRef: 'main',
        refType: '',
      });
    });

    it('forwards the emitted merge request action to the commit list actions', async () => {
      const mergeRequestAction = {
        text: 'Create merge request',
        href: '/merge_requests/new',
        testid: 'create-merge-request-link',
      };

      expect(findCommitActions().props('mergeRequestAction')).toBe(null);

      findCommitsMergeRequestButton().vm.$emit('merge-request-action', mergeRequestAction);
      await nextTick();

      expect(findCommitActions().props('mergeRequestAction')).toEqual(mergeRequestAction);
    });

    it('renders the filtered search component', () => {
      expect(findCommitFilteredSearch().exists()).toBe(true);
    });
  });

  describe('commits data', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('renders the correct number of day groups', () => {
      // mockCommitsNodes has 2 commits on 2025-06-23 and 1 on 2025-06-21
      expect(findDailyCommits()).toHaveLength(2);
    });

    it('hides loading skeleton after data loads', () => {
      expect(findLoadingSkeleton().exists()).toBe(false);
    });
  });

  describe('signature details', () => {
    beforeEach(async () => {
      createComponent(jest.fn().mockResolvedValue(mockCommitsWithSignaturesQueryResponse));
      await waitForPromises();
    });

    it('passes GPG, SSH and X.509 signature details from the query to the list', () => {
      expect(groupCommitsByDay).toHaveBeenCalledWith(
        expect.arrayContaining([
          expect.objectContaining({
            signature: expect.objectContaining({
              gpgKeyPrimaryKeyid: mockCommitsNodes[0].signature.gpgKeyPrimaryKeyid,
            }),
          }),
          expect.objectContaining({
            signature: expect.objectContaining({
              keyFingerprintSha256: mockSshSignature.keyFingerprintSha256,
            }),
          }),
          expect.objectContaining({
            signature: expect.objectContaining({
              x509Certificate: expect.objectContaining({
                subject: mockX509Signature.x509Certificate.subject,
                x509Issuer: expect.objectContaining({
                  subject: mockX509Signature.x509Certificate.x509Issuer.subject,
                  subjectKeyIdentifier:
                    mockX509Signature.x509Certificate.x509Issuer.subjectKeyIdentifier,
                }),
              }),
            }),
          }),
        ]),
      );
    });
  });

  describe('commit day rendering', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('renders time elements with correct data', () => {
      const timeElements = findTimeElements();
      expect(timeElements).toHaveLength(2);

      const expectedDateText = ['Jun 23, 2025', 'Jun 21, 2025'];
      const expectedDatetime = ['2025-06-23', '2025-06-21'];

      timeElements.wrappers.forEach((timeElement, index) => {
        expect(timeElement.attributes('datetime')).toBe(expectedDatetime[index]);
        expect(timeElement.text()).toBe(expectedDateText[index]);
      });
    });

    it('does not render a screen reader hint', () => {
      expect(wrapper.findAllByTestId('repeated-day-hint')).toHaveLength(0);
    });

    describe('when a day repeats non-consecutively', () => {
      beforeEach(async () => {
        groupCommitsByDay.mockReturnValue([
          { day: '2025-06-23', isRepeatedDay: false, commits: [mockCommitsNodes[0]] },
          { day: '2025-06-21', isRepeatedDay: false, commits: [mockCommitsNodes[2]] },
          { day: '2025-06-23', isRepeatedDay: true, commits: [mockCommitsNodes[1]] },
        ]);
        createComponent();
        await waitForPromises();
      });

      it('renders a screen reader hint only on the repeat occurrence', () => {
        const hints = wrapper.findAllByTestId('repeated-day-hint');
        expect(hints).toHaveLength(1);
        expect(hints.at(0).text()).toBe('This is another group of commits from this date.');
        expect(hints.at(0).classes()).toContain('gl-sr-only');
        expect(findDailyCommits().at(2).find('h2').text()).toContain(
          'This is another group of commits from this date.',
        );
      });
    });

    describe('when the authored date is outside the JS Date range', () => {
      let outOfRangeDay;
      let timeElements;

      beforeEach(async () => {
        outOfRangeDay = '+292278994-08-17T07:12:55+00:00';
        groupCommitsByDay.mockReturnValue([{ day: outOfRangeDay, commits: [mockCommitsNodes[0]] }]);
        createComponent();
        await waitForPromises();
        timeElements = findTimeElements();
      });

      it('renders the raw day string', () => {
        expect(timeElements.at(0).attributes('datetime')).toBe(outOfRangeDay);
        expect(timeElements.at(0).text()).toBe(outOfRangeDay);
      });
    });
  });

  describe('commit list items', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('passes correct commit data to each commit list item', () => {
      const firstDayCommits = findDailyCommits().at(0).findAllComponents(CommitListItem);

      expect(firstDayCommits).toHaveLength(2);

      expect(firstDayCommits.at(0).props('commit')).toMatchObject({
        id: mockCommitsNodes[0].id,
        title: mockCommitsNodes[0].title,
        authoredDate: mockCommitsNodes[0].authoredDate,
      });

      expect(firstDayCommits.at(1).props('commit')).toMatchObject({
        id: mockCommitsNodes[1].id,
        title: mockCommitsNodes[1].title,
        authoredDate: mockCommitsNodes[1].authoredDate,
      });

      const secondDayCommits = findDailyCommits().at(1).findAllComponents(CommitListItem);

      expect(secondDayCommits).toHaveLength(1);

      expect(secondDayCommits.at(0).props('commit')).toMatchObject({
        id: mockCommitsNodes[2].id,
        title: mockCommitsNodes[2].title,
        authoredDate: mockCommitsNodes[2].authoredDate,
      });
    });
  });

  describe('when no commits exist', () => {
    beforeEach(async () => {
      groupCommitsByDay.mockReturnValue([]);
      createComponent(jest.fn().mockResolvedValue(mockEmptyCommitsQueryResponse));
      await waitForPromises();
    });

    it('renders empty state message', () => {
      expect(findEmptyState().text()).toBe('No commits found');
    });

    it('does not render the filtered empty state', () => {
      expect(findFilteredEmptyState().exists()).toBe(false);
    });

    it('does not render day groups', () => {
      expect(findDailyCommits()).toHaveLength(0);
    });
  });

  describe('when filters match no commits', () => {
    const emptyHandler = jest.fn().mockResolvedValue(mockEmptyCommitsQueryResponse);

    beforeEach(() => {
      groupCommitsByDay.mockReturnValue([]);
      emptyHandler.mockClear();
    });

    it.each`
      filter                | routeQuery
      ${'author'}           | ${{ author: 'Administrator' }}
      ${'message'}          | ${{ message: 'nomatch' }}
      ${'committed_after'}  | ${{ committed_after: '2025-01-01' }}
      ${'committed_before'} | ${{ committed_before: '2025-01-01' }}
    `('renders the filtered empty state for the $filter filter', async ({ routeQuery }) => {
      createComponent(emptyHandler, routeQuery, { stubs: { GlEmptyState } });
      await waitForPromises();

      expect(findFilteredEmptyState().props()).toMatchObject({
        title: 'No results found',
        description: 'To widen your search, change or remove filters above.',
        illustrationName: 'empty-search-md',
      });
      expect(findClearFiltersButton().text()).toBe('Clear filters');
      expect(wrapper.text()).not.toContain('No commits found');
    });

    describe('when the query fails', () => {
      beforeEach(async () => {
        createComponent(
          jest.fn().mockRejectedValue(new Error('Invalid date')),
          { message: 'nomatch' },
          { stubs: { GlEmptyState } },
        );
        await waitForPromises();
      });

      it('renders the unfiltered empty state', () => {
        expect(findFilteredEmptyState().exists()).toBe(false);
        expect(findEmptyState().text()).toBe('No commits found');
      });
    });

    describe('when clicking Clear filters', () => {
      beforeEach(async () => {
        createComponent(
          emptyHandler,
          { message: 'nomatch', page_size: '50' },
          { stubs: { GlEmptyState } },
        );
        await waitForPromises();
        emptyHandler.mockClear();
      });

      it('refetches commits without filters and keeps the page size', async () => {
        findClearFiltersButton().vm.$emit('click');
        await waitForPromises();

        expect(emptyHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({
            author: null,
            query: null,
            committedAfter: null,
            committedBefore: null,
            first: 50,
          }),
        );
        expect(wrapper.vm.$route.query).toEqual({ page_size: '50' });
      });

      it('resets the filtered search bar tokens', async () => {
        const searchBefore = findCommitFilteredSearch().vm;

        findClearFiltersButton().vm.$emit('click');
        await waitForPromises();

        expect(findCommitFilteredSearch().vm).not.toBe(searchBefore);
        expect(findCommitFilteredSearch().props('initialFilterTokens')).toEqual([]);
      });

      it('tracks the filter event', () => {
        const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

        findClearFiltersButton().vm.$emit('click');

        expect(trackEventSpy).toHaveBeenCalledWith(
          'filter_commit_list',
          { label: 'none' },
          undefined,
        );
      });

      it('renders the unfiltered empty state', async () => {
        findClearFiltersButton().vm.$emit('click');
        await waitForPromises();

        expect(findFilteredEmptyState().exists()).toBe(false);
        expect(findEmptyState().text()).toBe('No commits found');
      });
    });
  });

  describe('date range validation', () => {
    const findInvalidDateRangeState = () =>
      wrapper.findComponentByTestId('commits-invalid-date-range-state');

    describe('when the URL has a committed after date later than the committed before date', () => {
      beforeEach(async () => {
        createComponent(
          commitsQueryHandler,
          { committed_after: '2025-12-31', committed_before: '2025-01-01' },
          { stubs: { GlEmptyState, GlSprintf } },
        );
        await waitForPromises();
      });

      it('renders the invalid date range state', () => {
        expect(findInvalidDateRangeState().props()).toMatchObject({
          title: 'Invalid date range',
          illustrationName: 'empty-search-md',
        });
        expect(findClearFiltersButton().text()).toBe('Clear filters');
      });

      it('explains how to fix the range', () => {
        expect(findInvalidDateRangeState().text()).toContain(
          "Choose a Committed after date that's on or before the Committed before date.",
        );
      });

      it('does not fetch commits with date filters or render commits', () => {
        expect(commitsQueryHandler).not.toHaveBeenCalledWith(
          expect.objectContaining({ committedAfter: expect.anything() }),
        );
        expect(commitsQueryHandler).not.toHaveBeenCalledWith(
          expect.objectContaining({ committedBefore: expect.anything() }),
        );
        expect(findDailyCommits()).toHaveLength(0);
      });

      describe('when clicking Clear filters', () => {
        beforeEach(async () => {
          findClearFiltersButton().vm.$emit('click');
          await waitForPromises();
        });

        it('fetches and renders commits without date filters', () => {
          expect(commitsQueryHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({ committedAfter: null, committedBefore: null }),
          );
          expect(findInvalidDateRangeState().exists()).toBe(false);
          expect(findDailyCommits()).toHaveLength(2);
        });
      });
    });

    describe('when the filter bar applies a reversed date range', () => {
      beforeEach(async () => {
        createComponent(commitsQueryHandler, {}, { stubs: { GlEmptyState } });
        await waitForPromises();
        commitsQueryHandler.mockClear();

        findCommitFilteredSearch().vm.$emit('filter', [
          { type: TOKEN_TYPE_COMMITTED_AFTER, value: { data: '2025-12-31' } },
          { type: TOKEN_TYPE_COMMITTED_BEFORE, value: { data: '2025-01-01' } },
        ]);
        await waitForPromises();
      });

      it('replaces the loaded commits with the invalid date range state', () => {
        expect(findInvalidDateRangeState().exists()).toBe(true);
        expect(findDailyCommits()).toHaveLength(0);
      });

      it('does not fetch commits', () => {
        expect(commitsQueryHandler).not.toHaveBeenCalled();
      });
    });

    describe('when both date filters are the same day', () => {
      beforeEach(async () => {
        createComponent(
          commitsQueryHandler,
          { committed_after: '2025-06-23', committed_before: '2025-06-23' },
          { stubs: { GlEmptyState } },
        );
        await waitForPromises();
      });

      it('fetches commits for that day', () => {
        expect(commitsQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            committedAfter: '2025-06-23T00:00:00.000Z',
            committedBefore: '2025-06-23T23:59:59.000Z',
          }),
        );
        expect(findInvalidDateRangeState().exists()).toBe(false);
        expect(findDailyCommits()).toHaveLength(2);
      });
    });

    describe('when browser navigation moves to a reversed date range', () => {
      let router;

      beforeEach(async () => {
        router = createRouter({ committed_after: '2025-06-01', committed_before: '2025-06-30' });
        createComponent(commitsQueryHandler, {}, { router, stubs: { GlEmptyState } });
        await waitForPromises();
        commitsQueryHandler.mockClear();
        await router.push({
          query: { committed_after: '2025-06-30', committed_before: '2025-06-01' },
        });
        await waitForPromises();
      });

      it('replaces the commits with the invalid date range state without fetching', () => {
        expect(findInvalidDateRangeState().exists()).toBe(true);
        expect(findDailyCommits()).toHaveLength(0);
        expect(commitsQueryHandler).not.toHaveBeenCalled();
      });

      describe('when navigating back to the valid range', () => {
        beforeEach(async () => {
          router.back();
          await waitForPromises();
        });

        it('renders the commits again', () => {
          expect(findInvalidDateRangeState().exists()).toBe(false);
          expect(findDailyCommits()).toHaveLength(2);
        });
      });
    });

    describe('when a date filter is malformed', () => {
      beforeEach(async () => {
        createComponent(
          commitsQueryHandler,
          { committed_after: '2025-01-01', committed_before: '1' },
          { stubs: { GlEmptyState } },
        );
        await waitForPromises();
      });

      it('leaves the error to the API instead of showing the invalid date range state', () => {
        expect(findInvalidDateRangeState().exists()).toBe(false);
        expect(commitsQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({ committedBefore: '1' }),
        );
      });
    });
  });

  describe('when query fails', () => {
    it('shows error alert with error message', async () => {
      createComponent(jest.fn().mockRejectedValue(new Error('Custom error message')));
      await waitForPromises();

      expect(createAlert).toHaveBeenCalledWith(
        expect.objectContaining({
          message: 'Custom error message',
          captureError: true,
        }),
      );
    });

    describe('when error has no message', () => {
      beforeEach(async () => {
        createAlert.mockClear();
        createComponent(jest.fn().mockRejectedValue(new Error()));
        await waitForPromises();
      });

      it('shows fallback error message', () => {
        expect(createAlert).toHaveBeenCalledWith(
          expect.objectContaining({
            message: 'Something went wrong while loading commits. Please try again.',
            captureError: true,
          }),
        );
      });
    });

    describe('when a field fails on some commits', () => {
      beforeEach(async () => {
        createAlert.mockClear();
        createComponent(
          jest.fn().mockResolvedValue({
            ...mockCommitsWithNullNodeQueryResponse,
            errors: [
              [0, 'latestPipeline'],
              [1, 'latestPipeline'],
              [3, 'sha'],
            ].map(([index, field]) => ({
              message: "Can't load this field",
              path: ['project', 'repository', 'commits', 'nodes', index, field],
            })),
          }),
        );
        await waitForPromises();
      });

      it('keeps the commits that loaded and drops the failed one', () => {
        expect(groupCommitsByDay).toHaveBeenLastCalledWith(
          mockCommitsNodes.map(({ id }) => expect.objectContaining({ id })),
        );
      });

      it('shows each error once', () => {
        expect(createAlert).toHaveBeenCalledWith(
          expect.objectContaining({
            message: "Some commit details couldn't be loaded: Can't load this field",
            captureError: true,
          }),
        );
      });
    });

    describe('when the commits fail to load', () => {
      beforeEach(async () => {
        createAlert.mockClear();
        createComponent(
          jest.fn().mockResolvedValue({
            data: { project: null },
            errors: [{ message: 'Commits failed', path: ['project'] }],
          }),
        );
        await waitForPromises();
      });

      it('shows error alert', () => {
        expect(createAlert).toHaveBeenCalledWith(
          expect.objectContaining({ message: 'Commits failed', captureError: true }),
        );
      });
    });
  });

  describe('performance instrumentation', () => {
    describe('when the query starts loading', () => {
      beforeEach(() => {
        createComponent();
      });

      it('marks the fetch start synchronously', () => {
        expect(performanceMarkAndMeasure).toHaveBeenCalledWith({
          sync: true,
          mark: 'commit-list-fetching-data',
        });
      });
    });

    describe('when the query resolves', () => {
      beforeEach(async () => {
        createComponent();
        await waitForPromises();
      });

      it('marks the render start and measures the data fetch', () => {
        expect(performanceMarkAndMeasure).toHaveBeenCalledWith({
          sync: true,
          mark: 'commit-list-rendering-data',
          measures: [
            {
              name: 'Commit List: Data fetch',
              start: 'commit-list-fetching-data',
              end: 'commit-list-rendering-data',
            },
          ],
        });
      });
    });

    it('marks the rendered point synchronously and measures the render after the DOM updates', async () => {
      createComponent();
      await waitForPromises();

      expect(performanceMarkAndMeasure).toHaveBeenCalledWith({
        sync: true,
        mark: 'commit-list-data-rendered',
        measures: [
          {
            name: 'Commit List: Render',
            start: 'commit-list-rendering-data',
            end: 'commit-list-data-rendered',
          },
        ],
      });
    });

    describe('when the render mark already exists', () => {
      beforeEach(async () => {
        window.performance.getEntriesByName = jest.fn().mockReturnValue([{}]);
        createComponent();
        await waitForPromises();
      });

      it('does not instrument the fetch again', () => {
        expect(performanceMarkAndMeasure).not.toHaveBeenCalledWith(
          expect.objectContaining({ mark: 'commit-list-rendering-data' }),
        );
      });
    });
  });

  describe('ref change', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    describe('when ref-change is emitted', () => {
      beforeEach(async () => {
        commitsQueryHandler.mockClear();
        findCommitRefSelector().vm.$emit('ref-change', 'feature-branch');
        await waitForPromises();
      });

      it('refetches commits with new ref', () => {
        expect(commitsQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            ref: 'feature-branch',
          }),
        );
      });
    });

    describe('when ref changes on the second page', () => {
      let handler;

      beforeEach(async () => {
        handler = jest.fn().mockResolvedValue(mockCommitsQueryResponseWithNextPage);
        createComponent(handler);
        await waitForPromises();
        findPagination().vm.$emit('next');
        await waitForPromises();
        handler.mockClear();
        findCommitRefSelector().vm.$emit('ref-change', 'other-branch');
        await waitForPromises();
      });

      it('resets pagination', () => {
        expect(handler).toHaveBeenCalledWith(
          expect.objectContaining({
            ref: 'other-branch',
            after: null,
          }),
        );
      });
    });
  });

  describe('pipelineRef', () => {
    const createComponentWithRefType = (refType, handler = commitsQueryHandler) =>
      createComponent(handler, {}, { provide: { refType } });

    describe('when refType is "heads"', () => {
      let handler;

      beforeEach(async () => {
        handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
        createComponentWithRefType('heads', handler);
        await waitForPromises();
      });

      it('passes currentRef as pipelineRef', () => {
        expect(handler).toHaveBeenCalledWith(
          expect.objectContaining({
            pipelineRef: 'main',
          }),
        );
      });
    });

    describe('when refType is "tags"', () => {
      let handler;

      beforeEach(async () => {
        handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
        createComponentWithRefType('tags', handler);
        await waitForPromises();
      });

      it('passes currentRef as pipelineRef', () => {
        expect(handler).toHaveBeenCalledWith(
          expect.objectContaining({
            pipelineRef: 'main',
          }),
        );
      });
    });

    describe('when refType is empty (commit SHA)', () => {
      let handler;

      beforeEach(async () => {
        handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
        createComponentWithRefType('', handler);
        await waitForPromises();
      });

      it('passes null as pipelineRef', () => {
        expect(handler).toHaveBeenCalledWith(
          expect.objectContaining({
            pipelineRef: null,
          }),
        );
      });
    });

    describe('when ref changes via header', () => {
      let handler;

      beforeEach(async () => {
        handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
        createComponentWithRefType('heads', handler);
        await waitForPromises();
        handler.mockClear();
        findCommitRefSelector().vm.$emit('ref-change', 'develop');
        await wrapper.vm.$router.push({
          path: `/${encodeURIComponent('develop')}/`,
          query: { ref_type: 'heads' },
        });
        await waitForPromises();
      });

      it('updates pipelineRef', () => {
        expect(handler).toHaveBeenCalledWith(
          expect.objectContaining({
            ref: 'refs/heads/develop',
            pipelineRef: 'develop',
          }),
        );
      });
    });

    it('syncs refType from route query on in-app ref switch (SHA to branch)', async () => {
      const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
      createComponentWithRefType('', handler);
      await waitForPromises();

      handler.mockClear();
      findCommitRefSelector().vm.$emit('ref-change', 'develop');
      await wrapper.vm.$router.push({
        path: `/${encodeURIComponent('develop')}/`,
        query: { ref_type: 'heads' },
      });
      await waitForPromises();

      expect(handler).toHaveBeenCalledWith(
        expect.objectContaining({
          ref: 'refs/heads/develop',
          pipelineRef: 'develop',
        }),
      );
    });

    it('resets pipelineRef to null on in-app ref switch from a branch to a commit SHA', async () => {
      // Start on a branch view (server injects refType='heads').
      const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
      createComponentWithRefType('heads', handler);
      await waitForPromises();

      // Selecting a commit SHA drops ref_type from the route query. The inject
      // fallback must NOT apply after the initial load, otherwise the SHA view
      // would stay incorrectly ref-scoped.
      handler.mockClear();
      findCommitRefSelector().vm.$emit('ref-change', 'abc123def');
      await wrapper.vm.$router.push({
        path: `/${encodeURIComponent('abc123def')}/`,
        query: {},
      });
      await waitForPromises();

      expect(handler).toHaveBeenCalledWith(
        expect.objectContaining({
          ref: 'abc123def',
          pipelineRef: null,
        }),
      );
    });
  });

  describe('ref disambiguation', () => {
    it.each`
      refType      | escapedRef         | ref
      ${'heads'}   | ${'main'}          | ${'refs/heads/main'}
      ${'tags'}    | ${'main'}          | ${'refs/tags/main'}
      ${'heads'}   | ${'feature%2Fdev'} | ${'refs/heads/feature/dev'}
      ${'HEADS'}   | ${'main'}          | ${'refs/heads/main'}
      ${'garbage'} | ${'main'}          | ${'main'}
      ${''}        | ${'main'}          | ${'main'}
    `(
      'sends ref "$ref" for escapedRef "$escapedRef" and ref_type "$refType"',
      async ({ refType, escapedRef, ref }) => {
        const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
        createComponent(handler, refType ? { ref_type: refType } : {}, { provide: { escapedRef } });
        await waitForPromises();

        expect(handler).toHaveBeenLastCalledWith(expect.objectContaining({ ref }));
      },
    );
  });

  describe('filtering', () => {
    let router;

    beforeEach(async () => {
      router = createRouter();
      createComponent(commitsQueryHandler, {}, { router });
      await waitForPromises();
    });

    describe('when filter is applied', () => {
      it('refetches commits with author filter', async () => {
        commitsQueryHandler.mockClear();

        findCommitFilteredSearch().vm.$emit('filter', [
          { type: 'author', value: { data: 'Administrator' } },
        ]);
        await waitForPromises();

        expect(commitsQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            author: 'Administrator',
            query: null,
          }),
        );
      });

      it('refetches commits with message filter', async () => {
        commitsQueryHandler.mockClear();

        findCommitFilteredSearch().vm.$emit('filter', [
          { type: 'message', value: { data: 'fix bug' } },
        ]);
        await waitForPromises();

        expect(commitsQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            author: null,
            query: 'fix bug',
          }),
        );
      });
    });

    it('treats free text search as message filter', async () => {
      commitsQueryHandler.mockClear();

      findCommitFilteredSearch().vm.$emit('filter', [
        { type: 'filtered-search-term', value: { data: 'search term' } },
      ]);
      await waitForPromises();

      expect(commitsQueryHandler).toHaveBeenCalledWith(
        expect.objectContaining({
          query: 'search term',
        }),
      );
    });

    describe('when the committed-after filter is applied', () => {
      beforeEach(async () => {
        commitsQueryHandler.mockClear();

        findCommitFilteredSearch().vm.$emit('filter', [
          { type: TOKEN_TYPE_COMMITTED_AFTER, value: { data: '2025-01-01' } },
        ]);
        await waitForPromises();
      });

      it('refetches commits with committed-after filter', () => {
        expect(commitsQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            committedAfter: '2025-01-01T00:00:00.000Z',
            committedBefore: null,
          }),
        );
      });
    });

    describe('when the committed-before filter is applied', () => {
      beforeEach(async () => {
        commitsQueryHandler.mockClear();

        findCommitFilteredSearch().vm.$emit('filter', [
          { type: TOKEN_TYPE_COMMITTED_BEFORE, value: { data: '2025-12-31' } },
        ]);
        await waitForPromises();
      });

      it('refetches commits up to the end of the chosen day', () => {
        expect(commitsQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            committedAfter: null,
            committedBefore: '2025-12-31T23:59:59.000Z',
          }),
        );
      });

      it('keeps the chosen day in the URL', () => {
        expect(router.currentRoute.query).toEqual({ committed_before: '2025-12-31' });
      });
    });

    describe('when both date filters are applied', () => {
      beforeEach(async () => {
        commitsQueryHandler.mockClear();
        findCommitFilteredSearch().vm.$emit('filter', [
          { type: TOKEN_TYPE_COMMITTED_AFTER, value: { data: '2025-01-01' } },
          { type: TOKEN_TYPE_COMMITTED_BEFORE, value: { data: '2025-12-31' } },
        ]);
        await waitForPromises();
      });

      it('refetches commits with date range filters', () => {
        expect(commitsQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            committedAfter: '2025-01-01T00:00:00.000Z',
            committedBefore: '2025-12-31T23:59:59.000Z',
          }),
        );
      });
    });

    describe('when empty filter array is passed', () => {
      beforeEach(async () => {
        findCommitFilteredSearch().vm.$emit('filter', [
          { type: 'author', value: { data: 'Administrator' } },
        ]);
        await waitForPromises();
        findCommitFilteredSearch().vm.$emit('filter', []);
        await waitForPromises();
      });

      it('clears filters', () => {
        expect(findDailyCommits()).toHaveLength(2);
      });
    });
  });

  describe('filter_commit_list event tracking', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('tracks filter event with author label', () => {
      const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

      findCommitFilteredSearch().vm.$emit('filter', [
        { type: 'author', value: { data: 'Administrator' } },
      ]);

      expect(trackEventSpy).toHaveBeenCalledWith(
        'filter_commit_list',
        { label: 'author' },
        undefined,
      );
    });

    it('tracks filter event with message label', () => {
      const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

      findCommitFilteredSearch().vm.$emit('filter', [
        { type: 'message', value: { data: 'fix bug' } },
      ]);

      expect(trackEventSpy).toHaveBeenCalledWith(
        'filter_commit_list',
        { label: 'message' },
        undefined,
      );
    });

    it('tracks filter event with message label for filtered-search-term token type', () => {
      const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

      findCommitFilteredSearch().vm.$emit('filter', [
        { type: 'filtered-search-term', value: { data: 'fix bug' } },
      ]);

      expect(trackEventSpy).toHaveBeenCalledWith(
        'filter_commit_list',
        { label: 'message' },
        undefined,
      );
    });

    describe('when both filters are applied', () => {
      let trackEventSpy;

      beforeEach(() => {
        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));
        findCommitFilteredSearch().vm.$emit('filter', [
          { type: 'author', value: { data: 'Administrator' } },
          { type: 'message', value: { data: 'fix bug' } },
        ]);
      });

      it('tracks filter event with combined label', () => {
        expect(trackEventSpy).toHaveBeenCalledWith(
          'filter_commit_list',
          { label: 'author,message' },
          undefined,
        );
      });
    });

    it('tracks filter event with committed-after label', () => {
      const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

      findCommitFilteredSearch().vm.$emit('filter', [
        { type: TOKEN_TYPE_COMMITTED_AFTER, value: { data: '2025-01-01' } },
      ]);

      expect(trackEventSpy).toHaveBeenCalledWith(
        'filter_commit_list',
        { label: 'committed-after' },
        undefined,
      );
    });

    it('tracks filter event with committed-before label', () => {
      const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

      findCommitFilteredSearch().vm.$emit('filter', [
        { type: TOKEN_TYPE_COMMITTED_BEFORE, value: { data: '2025-12-31' } },
      ]);

      expect(trackEventSpy).toHaveBeenCalledWith(
        'filter_commit_list',
        { label: 'committed-before' },
        undefined,
      );
    });

    describe('when both date filters are applied', () => {
      let trackEventSpy;

      beforeEach(() => {
        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));
        findCommitFilteredSearch().vm.$emit('filter', [
          { type: TOKEN_TYPE_COMMITTED_AFTER, value: { data: '2025-01-01' } },
          { type: TOKEN_TYPE_COMMITTED_BEFORE, value: { data: '2025-12-31' } },
        ]);
      });

      it('tracks filter event with date range labels', () => {
        expect(trackEventSpy).toHaveBeenCalledWith(
          'filter_commit_list',
          { label: 'committed-after,committed-before' },
          undefined,
        );
      });
    });

    describe('when filters are cleared', () => {
      let trackEventSpy;

      beforeEach(() => {
        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));
        findCommitFilteredSearch().vm.$emit('filter', []);
      });

      it('tracks filter event with none label', () => {
        expect(trackEventSpy).toHaveBeenCalledWith(
          'filter_commit_list',
          { label: 'none' },
          undefined,
        );
      });
    });
  });

  describe('pagination', () => {
    describe('when there is no next page', () => {
      beforeEach(async () => {
        createComponent();
        await waitForPromises();
      });

      it('does not render pagination buttons but still shows page size selector', () => {
        expect(findPagination().exists()).toBe(false);
        expect(findPageSizeSelector().exists()).toBe(true);
      });
    });

    describe('when there is a next page', () => {
      let handler;

      beforeEach(async () => {
        handler = jest.fn().mockResolvedValue(mockCommitsQueryResponseWithNextPage);
        createComponent(handler);
        await waitForPromises();
      });

      it('renders pagination controls', () => {
        expect(findPagination().exists()).toBe(true);
        expect(findPageSizeSelector().exists()).toBe(true);
      });

      it('passes correct props to pagination', () => {
        expect(findPagination().props()).toMatchObject({
          hasPreviousPage: false,
          hasNextPage: true,
        });
      });

      describe('when clicking next', () => {
        beforeEach(async () => {
          handler.mockClear();
          findPagination().vm.$emit('next');
          await waitForPromises();
        });

        it('fetches next page', () => {
          expect(handler).toHaveBeenCalledWith(expect.objectContaining({ after: 'end-cursor-1' }));
        });
      });

      it('enables previous button after navigating to next page', async () => {
        handler.mockResolvedValue(mockCommitsQueryResponseSecondPage);
        findPagination().vm.$emit('next');
        await waitForPromises();

        expect(findPagination().props('hasPreviousPage')).toBe(true);
      });

      describe('when on the second page', () => {
        beforeEach(async () => {
          handler.mockResolvedValue(mockCommitsQueryResponseSecondPage);
          findPagination().vm.$emit('next');
          await waitForPromises();
        });

        it('navigates back to first page after clicking prev', async () => {
          expect(findPagination().props('hasPreviousPage')).toBe(true);

          findPagination().vm.$emit('prev');
          await waitForPromises();

          expect(findPagination().props('hasPreviousPage')).toBe(false);
        });
      });
    });

    describe('page size selector', () => {
      let handler;

      beforeEach(async () => {
        handler = jest.fn().mockResolvedValue(mockCommitsQueryResponseWithNextPage);
        createComponent(handler);
        await waitForPromises();
      });

      describe('when changed', () => {
        beforeEach(async () => {
          handler.mockClear();
          findPageSizeSelector().vm.$emit('input', 50);
          await waitForPromises();
        });

        it('refetches with new page size', () => {
          expect(handler).toHaveBeenCalledWith(expect.objectContaining({ first: 50 }));
        });
      });

      describe('when page size changes on the second page', () => {
        beforeEach(async () => {
          findPagination().vm.$emit('next');
          await waitForPromises();
          handler.mockClear();
          findPageSizeSelector().vm.$emit('input', 50);
          await waitForPromises();
        });

        it('resets to first page', () => {
          expect(handler).toHaveBeenCalledWith(expect.objectContaining({ after: null }));
        });
      });
    });

    describe('when filters are applied', () => {
      let handler;

      beforeEach(async () => {
        handler = jest.fn().mockResolvedValue(mockCommitsQueryResponseWithNextPage);
        createComponent(handler);
        await waitForPromises();
      });

      describe('when filter changes', () => {
        beforeEach(async () => {
          findPagination().vm.$emit('next');
          await waitForPromises();
          handler.mockClear();
          findCommitFilteredSearch().vm.$emit('filter', [
            { type: 'author', value: { data: 'Administrator' } },
          ]);
          await waitForPromises();
        });

        it('resets pagination', () => {
          expect(handler).toHaveBeenCalledWith(expect.objectContaining({ after: null }));
        });
      });
    });
  });

  describe('URL synchronization', () => {
    describe('reading from URL on mount', () => {
      it('initializes filters from URL query parameters', async () => {
        const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
        createComponent(handler, { author: 'john.doe', message: 'fix bug', page_size: '50' });
        await waitForPromises();

        expect(handler).toHaveBeenCalledWith(
          expect.objectContaining({
            author: 'john.doe',
            query: 'fix bug',
            first: 50,
          }),
        );

        expect(findCommitFilteredSearch().props('initialFilterTokens')).toEqual([
          { type: 'author', value: { data: 'john.doe', operator: '=' } },
          { type: 'message', value: { data: 'fix bug', operator: '=' } },
        ]);
      });

      describe('when URL has no query parameters', () => {
        let handler;

        beforeEach(async () => {
          handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
          createComponent(handler, {});
          await waitForPromises();
        });

        it('uses default values', () => {
          expect(handler).toHaveBeenCalledWith(
            expect.objectContaining({
              author: null,
              query: null,
              first: 20,
            }),
          );

          expect(findCommitFilteredSearch().props('initialFilterTokens')).toEqual([]);
        });
      });

      it('handles invalid page_size by using default', async () => {
        const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
        createComponent(handler, { page_size: 'invalid' });
        await waitForPromises();

        expect(handler).toHaveBeenCalledWith(expect.objectContaining({ first: 20 }));
      });

      describe('when the URL has date filters', () => {
        beforeEach(async () => {
          createComponent(commitsQueryHandler, {
            committed_after: '2025-06-01',
            committed_before: '2025-06-30',
          });
          await waitForPromises();
        });

        it('fetches commits from the start of the first day to the end of the last day', () => {
          expect(commitsQueryHandler).toHaveBeenCalledWith(
            expect.objectContaining({
              committedAfter: '2025-06-01T00:00:00.000Z',
              committedBefore: '2025-06-30T23:59:59.000Z',
            }),
          );
        });

        it('keeps the chosen days in the filter tokens', () => {
          expect(findCommitFilteredSearch().props('initialFilterTokens')).toEqual([
            { type: 'committed-after', value: { data: '2025-06-01', operator: '=' } },
            { type: 'committed-before', value: { data: '2025-06-30', operator: '=' } },
          ]);
        });
      });

      describe('when the browser is not in UTC', () => {
        beforeEach(async () => {
          timezoneMock.register('US/Pacific');
          createComponent(commitsQueryHandler, {
            committed_after: '2025-06-01',
            committed_before: '2025-06-30',
          });
          await waitForPromises();
        });

        afterEach(() => {
          timezoneMock.unregister();
        });

        it('sends the bounds of the local days', () => {
          expect(commitsQueryHandler).toHaveBeenCalledWith(
            expect.objectContaining({
              committedAfter: '2025-06-01T07:00:00.000Z',
              committedBefore: '2025-07-01T06:59:59.000Z',
            }),
          );
        });
      });

      it.each`
        value
        ${'2025-13-45'}
        ${'1'}
      `('sends a malformed date ($value) to the API unchanged', async ({ value }) => {
        createComponent(commitsQueryHandler, { committed_after: value, committed_before: value });
        await waitForPromises();

        expect(commitsQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({ committedAfter: value, committedBefore: value }),
        );
      });
    });

    describe('writing to URL when filters change', () => {
      it.each`
        description               | filters                                                                                             | expectedQuery
        ${'author only'}          | ${[{ type: 'author', value: { data: 'john' } }]}                                                    | ${{ author: 'john' }}
        ${'message only'}         | ${[{ type: 'message', value: { data: 'fix bug' } }]}                                                | ${{ message: 'fix bug' }}
        ${'author and message'}   | ${[{ type: 'author', value: { data: 'admin' } }, { type: 'message', value: { data: 'refactor' } }]} | ${{ author: 'admin', message: 'refactor' }}
        ${'clearing all filters'} | ${[]}                                                                                               | ${{}}
      `('updates URL for $description', async ({ filters, expectedQuery }) => {
        createComponent(commitsQueryHandler, filters.length === 0 ? { author: 'existing' } : {});
        await waitForPromises();

        const pushSpy = jest.spyOn(wrapper.vm.$router, 'push');

        findCommitFilteredSearch().vm.$emit('filter', filters);
        await waitForPromises();

        expect(pushSpy).toHaveBeenCalledWith({ query: expectedQuery });
      });

      describe('when page size changes', () => {
        let pushSpy;

        beforeEach(async () => {
          const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponseWithNextPage);
          createComponent(handler);
          await waitForPromises();
          pushSpy = jest.spyOn(wrapper.vm.$router, 'push');
          findPageSizeSelector().vm.$emit('input', 50);
          await waitForPromises();
        });

        it('updates URL with page_size', () => {
          expect(pushSpy).toHaveBeenCalledWith({ query: { page_size: '50' } });
        });
      });

      describe('when page size equals the default', () => {
        let pushSpy;

        beforeEach(async () => {
          const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponseWithNextPage);
          createComponent(handler, { page_size: '50' });
          await waitForPromises();
          pushSpy = jest.spyOn(wrapper.vm.$router, 'push');
          findPageSizeSelector().vm.$emit('input', 20);
          await waitForPromises();
        });

        it('omits page_size from URL', () => {
          expect(pushSpy).toHaveBeenCalledWith({ query: {} });
        });
      });

      describe('when the URL already has a page_size', () => {
        let pushSpy;

        beforeEach(async () => {
          createComponent(commitsQueryHandler, { page_size: '50' });
          await waitForPromises();
          pushSpy = jest.spyOn(wrapper.vm.$router, 'push');
          findCommitFilteredSearch().vm.$emit('filter', [
            { type: 'author', value: { data: 'admin' } },
          ]);
          await waitForPromises();
        });

        it('preserves page_size', () => {
          expect(pushSpy).toHaveBeenCalledWith({ query: { author: 'admin', page_size: '50' } });
        });
      });

      describe.each`
        source                      | provide                 | routeQuery
        ${'the injected ref type'}  | ${{ refType: 'heads' }} | ${{}}
        ${'the ref_type URL param'} | ${{}}                   | ${{ ref_type: 'tags' }}
      `('when the ref type comes from $source', ({ provide, routeQuery }) => {
        const expectedRefType = provide.refType || routeQuery.ref_type;

        beforeEach(async () => {
          createComponent(commitsQueryHandler, routeQuery, { provide });
          await waitForPromises();
          commitsQueryHandler.mockClear();
        });

        describe('when filtering', () => {
          beforeEach(async () => {
            findCommitFilteredSearch().vm.$emit('filter', [
              { type: 'message', value: { data: 'fix' } },
            ]);
            await waitForPromises();
          });

          it('keeps ref_type in the URL and the ref qualified', () => {
            expect(wrapper.vm.$route.query).toEqual({ ref_type: expectedRefType, message: 'fix' });
            expect(findCommitRefSelector().props('currentRefType')).toBe(expectedRefType);
            expect(commitsQueryHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({ ref: `refs/${expectedRefType}/main`, query: 'fix' }),
            );
          });
        });

        describe('when filters are cleared', () => {
          beforeEach(async () => {
            findCommitFilteredSearch().vm.$emit('filter', [
              { type: 'message', value: { data: 'fix' } },
            ]);
            await waitForPromises();
            findCommitFilteredSearch().vm.$emit('filter', []);
            await waitForPromises();
          });

          it('keeps ref_type in the URL', () => {
            expect(wrapper.vm.$route.query).toEqual({ ref_type: expectedRefType });
            expect(findCommitRefSelector().props('currentRefType')).toBe(expectedRefType);
          });
        });
      });

      it('does not update URL if query has not changed', async () => {
        createComponent(commitsQueryHandler, { author: 'admin' });
        await waitForPromises();

        const pushSpy = jest.spyOn(wrapper.vm.$router, 'push');

        findCommitFilteredSearch().vm.$emit('filter', [
          { type: 'author', value: { data: 'admin' } },
        ]);
        await waitForPromises();

        expect(pushSpy).not.toHaveBeenCalled();
      });
    });

    describe('route watcher for browser navigation', () => {
      describe('when route changes', () => {
        it('refetches commits with new filters', async () => {
          const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
          createComponent(handler);
          await waitForPromises();

          handler.mockClear();

          await wrapper.vm.$router.push({ query: { author: 'new-author', message: 'fix' } });
          await waitForPromises();

          expect(handler).toHaveBeenCalledWith(
            expect.objectContaining({
              author: 'new-author',
              query: 'fix',
            }),
          );

          expect(findCommitFilteredSearch().props('initialFilterTokens')).toEqual([
            { type: 'author', value: { data: 'new-author', operator: '=' } },
            { type: 'message', value: { data: 'fix', operator: '=' } },
          ]);
        });

        it('resets pagination', async () => {
          const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponseWithNextPage);
          createComponent(handler);
          await waitForPromises();

          findPagination().vm.$emit('next');
          await waitForPromises();

          handler.mockClear();

          await wrapper.vm.$router.push({ query: { author: 'admin' } });
          await waitForPromises();

          expect(handler).toHaveBeenCalledWith(expect.objectContaining({ after: null }));
        });
      });
    });

    describe('ref changes via route path', () => {
      it('extracts and uses ref from initial route path', async () => {
        const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
        createComponent(handler);
        await waitForPromises();

        expect(handler).toHaveBeenCalledWith(expect.objectContaining({ ref: 'main' }));
      });

      it('handles encoded refs in initial route path', async () => {
        const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
        createComponent(handler, {}, { provide: { escapedRef: 'feature%2Fmy-branch' } });
        await waitForPromises();

        expect(handler).toHaveBeenCalledWith(expect.objectContaining({ ref: 'feature/my-branch' }));
      });

      describe('when escapedRef contains an unencoded slash', () => {
        let handler;

        beforeEach(async () => {
          // The backend's escape_path keeps '/' unencoded, so the route path has literal slashes.
          // syncRefFromRoute must use the injected escapedRef instead of parsing route path segments.
          const escapedRef = 'feature/my-branch';
          handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
          const router = new VueRouter({
            mode: 'abstract',
            routes: [
              { path: `/${escapedRef}/:path*`, name: 'commitsPath', component: CommitListApp },
              {
                path: `/${decodeURI(escapedRef)}/:path*`,
                name: 'commitsPathDecoded',
                component: CommitListApp,
              },
              { path: '/:ref/:path*', name: 'commitsAnyRef', component: CommitListApp },
            ],
          });
          await router.push('/feature/my-branch/');
          createComponent(handler, {}, { provide: { escapedRef }, router });
          await waitForPromises();
        });

        it('resolves the full ref, not only the first path segment', () => {
          expect(handler).toHaveBeenCalledWith(
            expect.objectContaining({ ref: 'feature/my-branch' }),
          );
        });
      });
    });
  });

  describe('file path filtering', () => {
    const createPathRouter = (filePath = '', routeQuery = {}) => {
      const router = new VueRouter({
        mode: 'abstract',
        routes: [
          { path: '/main/:path*', name: 'commitsPath', component: CommitListApp },
          { path: '/:ref/:path*', name: 'commitsAnyRef', component: CommitListApp },
          { path: '/:pathMatch(.*)*', redirect: '/main' },
        ],
      });
      router.push({ path: filePath ? `/main/${filePath}` : '/main', query: routeQuery });
      return router;
    };

    const createComponentWithPath = (handler, filePath = '', routeQuery = {}) =>
      createComponent(handler, {}, { router: createPathRouter(filePath, routeQuery) });

    it('passes file path to GraphQL query', async () => {
      const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
      createComponentWithPath(handler, 'app/models/user.rb');
      await waitForPromises();

      expect(handler).toHaveBeenCalledWith(expect.objectContaining({ path: 'app/models/user.rb' }));
    });

    it('passes the file path to the commit actions component', async () => {
      const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
      createComponentWithPath(handler, 'app/models/user.rb');
      await waitForPromises();

      expect(findCommitActions().props('filePath')).toBe('app/models/user.rb');
    });

    it('passes the file path to the commit list items', async () => {
      const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
      createComponentWithPath(handler, 'app/models/user.rb');
      await waitForPromises();

      expect(wrapper.findComponent(CommitListItem).props('currentPath')).toBe('app/models/user.rb');
    });

    describe('when no file path in route', () => {
      let handler;

      beforeEach(async () => {
        handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
        createComponentWithPath(handler);
        await waitForPromises();
      });

      it('passes null path', () => {
        expect(handler).toHaveBeenCalledWith(expect.objectContaining({ path: null }));
      });
    });

    it('preserves file path after ref change', async () => {
      const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
      createComponentWithPath(handler, 'app/models/user.rb');
      await waitForPromises();

      handler.mockClear();
      findCommitRefSelector().vm.$emit('ref-change', 'develop');
      await waitForPromises();

      expect(handler).toHaveBeenCalledWith(
        expect.objectContaining({ ref: 'develop', path: 'app/models/user.rb' }),
      );
    });

    describe('when navigating via breadcrumbs', () => {
      let handler;

      beforeEach(async () => {
        handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
        createComponentWithPath(handler, 'app/models/user.rb');
        await waitForPromises();
        handler.mockClear();
        await wrapper.vm.$router.push('/main/app/models');
        await waitForPromises();
      });

      it('updates path', () => {
        expect(handler).toHaveBeenCalledWith(expect.objectContaining({ path: 'app/models' }));
      });
    });

    // Matches the 'commitsAnyRef' wildcard route.
    describe('when switching ref hits the wildcard fallback route', () => {
      beforeEach(async () => {
        const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
        createComponentWithPath(handler, 'app/models/user.rb');
        await waitForPromises();
        // The ref is a single segment, so params.path is reliable.
        await wrapper.vm.$router.push('/develop/app/models/user.rb');
        await waitForPromises();
      });

      it('preserves path', () => {
        expect(wrapper.vm.currentPath).toBe('app/models/user.rb');
      });
    });

    it('correctly parses ref with slashes via the wildcard fallback route', async () => {
      const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
      createComponentWithPath(handler, 'app/models/user.rb');
      await waitForPromises();

      handler.mockClear();

      // Refs containing '/' are encoded with encodeURIComponent so the
      // ref becomes a single path segment (feature%2Ffoo).
      await wrapper.vm.$router.push(`/${encodeURIComponent('feature/foo')}/app/models/user.rb`);
      await waitForPromises();

      expect(handler).toHaveBeenCalledWith(
        expect.objectContaining({ ref: 'feature/foo', path: 'app/models/user.rb' }),
      );
    });

    it('resolves ref on browser back to a previously visited slashed ref', async () => {
      const handler = jest.fn().mockResolvedValue(mockCommitsQueryResponse);
      createComponentWithPath(handler);
      await waitForPromises();

      // Simulate switching to a slashed ref, then switching away, then
      // navigating back (browser back).  The back navigation is a plain
      // router.push without a ref-change emit — only the route watcher fires.
      const refA = 'feature/foo';
      const refB = 'bugfix/bar';

      // Switch to refA (in-app: ref-change + router push)
      findCommitRefSelector().vm.$emit('ref-change', refA);
      await wrapper.vm.$router.push(`/${encodeURIComponent(refA)}/`);
      await waitForPromises();

      // Switch to refB
      findCommitRefSelector().vm.$emit('ref-change', refB);
      await wrapper.vm.$router.push(`/${encodeURIComponent(refB)}/`);
      await waitForPromises();

      // Verify we're on refB
      expect(wrapper.vm.currentRef).toBe(refB);

      handler.mockClear();

      // Browser back to refA — only the route changes, no ref-change event.
      // This is the scenario that broke before: syncRefFromRoute must parse
      // the encoded ref from route.params.ref.
      wrapper.vm.$router.back();
      await waitForPromises();

      expect(wrapper.vm.currentRef).toBe(refA);
    });

    describe('when route path changes', () => {
      let handler;

      beforeEach(async () => {
        handler = jest.fn().mockResolvedValue(mockCommitsQueryResponseWithNextPage);
        createComponentWithPath(handler, 'app/models/user.rb');
        await waitForPromises();
        findPagination().vm.$emit('next');
        await waitForPromises();
        handler.mockClear();
        await wrapper.vm.$router.push('/main/app');
        await waitForPromises();
      });

      it('resets pagination', () => {
        expect(handler).toHaveBeenCalledWith(expect.objectContaining({ path: 'app', after: null }));
      });
    });
  });

  describe('pull mirror status', () => {
    const CommitListMirrorStatusStub = {
      name: 'CommitListMirrorStatus',
      props: ['currentRef', 'currentRefType'],
      template: '<div />',
    };
    const findMirrorStatus = () => wrapper.findComponent(CommitListMirrorStatusStub);

    describe('when the project is a pull mirror', () => {
      beforeEach(async () => {
        createComponent(
          commitsQueryHandler,
          {},
          {
            provide: { pullMirror: { url: 'https://example.com/repo.git' }, refType: 'heads' },
            stubs: { CommitListMirrorStatus: CommitListMirrorStatusStub },
          },
        );
        await waitForPromises();
      });

      it('renders the mirror status for the current ref', () => {
        expect(findMirrorStatus().props()).toEqual({ currentRef: 'main', currentRefType: 'heads' });
      });
    });

    describe('when the project is not a pull mirror', () => {
      beforeEach(async () => {
        createComponent(
          commitsQueryHandler,
          {},
          {
            stubs: { CommitListMirrorStatus: CommitListMirrorStatusStub },
          },
        );
        await waitForPromises();
      });

      it('does not render the alerts area', () => {
        expect(findMirrorStatus().exists()).toBe(false);
        expect(wrapper.findByTestId('base-layout-alerts').exists()).toBe(false);
      });
    });
  });
});
