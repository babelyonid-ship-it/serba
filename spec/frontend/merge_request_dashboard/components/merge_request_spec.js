import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlLabel, GlLink, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import MergeRequest from '~/merge_request_dashboard/components/merge_request.vue';
import StatusBadge from '~/merge_request_dashboard/components/status_badge.vue';
import CiIcon from '~/vue_shared/components/ci_icon/ci_icon.vue';
import isShowingLabelsQuery from '~/graphql_shared/client/is_showing_labels.query.graphql';
import diffStatsQuery from '~/merge_request_dashboard/queries/diff_stats.query.graphql';

Vue.use(VueApollo);

describe('Merge request dashboard merge request component', () => {
  let wrapper;

  const findBrokenBadge = () => wrapper.findByTestId('mr-broken-badge');
  const findMilestoneLink = () => wrapper.find('[data-reference-type="milestone"]');

  function createComponent(
    mergeRequest = {},
    newMergeRequestIds = [],
    {
      isShowingLabels = false,
      stubs = {},
      diffStatsSummary = { fileCount: 1, additions: 100, deletions: 50 },
    } = {},
  ) {
    const mockApollo = createMockApollo([
      [
        diffStatsQuery,
        jest.fn().mockResolvedValue({
          data: {
            mergeRequest: {
              id: 1,
              diffStatsSummary,
            },
          },
        }),
      ],
    ]);

    mockApollo.clients.defaultClient.cache.writeQuery({
      query: isShowingLabelsQuery,
      data: {
        isShowingLabels,
      },
    });

    wrapper = shallowMountExtended(MergeRequest, {
      apolloProvider: mockApollo,
      propsData: {
        listId: 'returned_to_you',
        newMergeRequestIds,
        mergeRequest: {
          id: 1,
          state: 'opened',
          reference: '!123456',
          title: 'Merge request title',
          webPath: '/gitlab-org/gitlab/-/merge_requests/123456',
          author: {
            name: 'John Smith',
            webPath: '/root',
          },
          milestone: {
            id: 'gid://gitlab/Milestone/10',
            title: '17.0',
            webPath: '/groups/gitlab-org/-/milestones/10',
          },
          assignees: {
            nodes: [
              {
                id: 'gid://gitlab/User/1',
                avatarUrl: '',
                name: 'John Smith',
                username: 'jsmith',
                webUrl: 'https://gitlab.com/root',
                webPath: '/root',
              },
            ],
          },
          reviewers: {
            nodes: [
              {
                id: 'gid://gitlab/User/1',
                avatarUrl: '',
                name: 'John Smith',
                username: 'jsmith',
                webUrl: 'https://gitlab.com/root',
                webPath: '/root',
                mergeRequestInteraction: {
                  updatedAt: '2024-04-22T10:13:09Z',
                },
              },
              {
                id: 'gid://gitlab/User/2',
                avatarUrl: '',
                name: 'John Smith',
                username: 'jsmith',
                webUrl: 'https://gitlab.com/root',
                webPath: '/root',
              },
            ],
          },
          labels: {
            nodes: [
              {
                color: '#125e9b',
                description: null,
                id: 'gid://gitlab/ProjectLabel/81',
                textColor: '#FFFFFF',
                title: 'Caliber',
                __typename: 'Label',
              },
            ],
          },
          userNotesCount: 5,
          createdAt: '2024-04-22T10:13:09Z',
          updatedAt: '2024-04-19T14:34:42Z',
          diffStatsSummary: {
            fileCount: 1,
            additions: 100,
            deletions: 50,
          },
          ...mergeRequest,
        },
      },
      stubs,
    });
  }

  afterEach(() => {
    window.gon = {};
  });

  it('renders template', () => {
    createComponent();

    expect(wrapper.element).toMatchSnapshot();
  });

  describe('diff stats', () => {
    const findAdditions = () => wrapper.findByTestId('diff-stats-additions');
    const findDeletions = () => wrapper.findByTestId('diff-stats-deletions');

    it.each`
      additions | deletions | added    | removed
      ${100}    | ${50}     | ${true}  | ${true}
      ${100}    | ${0}      | ${true}  | ${false}
      ${0}      | ${50}     | ${false} | ${true}
      ${0}      | ${0}      | ${false} | ${false}
    `(
      'shows only non-zero line changes for $additions additions and $deletions deletions',
      async ({ additions, deletions, added, removed }) => {
        createComponent({}, [], {
          stubs: { GlSprintf },
          diffStatsSummary: { fileCount: 1, additions, deletions },
        });
        await waitForPromises();

        expect(findAdditions().exists()).toBe(added);
        expect(findDeletions().exists()).toBe(removed);
      },
    );
  });

  it('renders CI icon for headPipeline', () => {
    createComponent({
      headPipeline: {
        id: 'gid://gitlab/Ci::Pipeline/1',
        detailedStatus: {
          id: 'success-1',
          icon: 'status_success',
          text: 'Passed',
          detailsPath: '/',
        },
      },
    });

    expect(wrapper.findComponent(CiIcon).exists()).toBe(true);
    expect(wrapper.findComponent(CiIcon).props('status')).toEqual({
      id: 'success-1',
      icon: 'status_success',
      text: 'Passed',
      detailsPath: '/',
    });
  });

  it('renders status badge component', () => {
    createComponent({});

    expect(wrapper.findComponent(StatusBadge).exists()).toBe(true);
  });

  describe.each`
    state       | exists   | test
    ${'opened'} | ${true}  | ${'renders'}
    ${'closed'} | ${false} | ${'does not render'}
    ${'merged'} | ${false} | ${'does not render'}
  `('when state is $state', ({ state, exists, test }) => {
    beforeEach(() => {
      createComponent({ state });
    });

    it(`${test} broken badge`, () => {
      expect(findBrokenBadge().exists()).toBe(exists);
    });
  });

  describe.each`
    isShowingLabels | exists   | existsText
    ${false}        | ${false} | ${'does not render'}
    ${true}         | ${true}  | ${'renders'}
  `('when isShowingLabels is $isShowingLabels', ({ exists, isShowingLabels, existsText }) => {
    beforeEach(() => {
      createComponent({}, [], { isShowingLabels });
    });

    it(`${existsText} labels`, () => {
      expect(wrapper.findByTestId('labels-container').exists()).toBe(exists);
      expect(wrapper.findComponent(GlLabel).exists()).toBe(exists);
    });
  });

  describe('when newMergeRequestIds includes the merge request ID', () => {
    beforeEach(() => {
      createComponent({}, [1]);
    });

    it('sets background', () => {
      expect(wrapper.classes()).toContain('gl-bg-feedback-success');
    });
  });

  it('links the title to the merge request `webPath`', () => {
    createComponent();

    expect(wrapper.findComponent(GlLink).attributes('href')).toBe(
      '/gitlab-org/gitlab/-/merge_requests/123456',
    );
  });

  it('links the author to their `webPath`', () => {
    createComponent({}, [], { stubs: { GlSprintf } });

    expect(wrapper.find('.js-user-link').attributes('href')).toBe('/root');
  });

  describe('milestone', () => {
    it('renders milestone as a link with popover attributes', () => {
      createComponent({}, [], { stubs: { GlSprintf } });
      const milestoneLink = findMilestoneLink();

      expect(milestoneLink.exists()).toBe(true);
      expect(milestoneLink.text()).toContain('17.0');
      expect(milestoneLink.attributes()).toMatchObject({
        href: '/groups/gitlab-org/-/milestones/10',
        'data-reference-type': 'milestone',
        'data-placement': 'top',
        'data-milestone': '10',
      });
    });

    describe('when milestone is absent', () => {
      beforeEach(() => {
        createComponent({ milestone: null }, [], { stubs: { GlSprintf } });
      });

      it('does not render milestone link', () => {
        expect(findMilestoneLink().exists()).toBe(false);
      });
    });
  });

  describe('when reviewer is current user and has mergeRequestInteraction.updatedAt', () => {
    beforeEach(() => {
      window.gon = { current_user_id: 1 };

      createComponent({});
    });

    it('renders reviewer updated at', () => {
      const reviewerUpdatedAt = wrapper.findComponentByTestId('reviewer-updated-at');

      expect(reviewerUpdatedAt.exists()).toBe(true);
      expect(reviewerUpdatedAt.props('time')).toBe('2024-04-22T10:13:09Z');
    });
  });

  describe('when reviewer is not current user', () => {
    beforeEach(() => {
      window.gon = { current_user_id: 2 };

      createComponent({});
    });

    it('does not render reviewer updated at', () => {
      const reviewerUpdatedAt = wrapper.findByTestId('reviewer-updated-at');

      expect(reviewerUpdatedAt.exists()).toBe(false);
    });
  });
});
