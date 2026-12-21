import { GlBadge, GlLink, GlLabel, GlIcon, GlFormCheckbox, GlSprintf } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { useFakeDate } from 'helpers/fake_date';
import { TEST_HOST } from 'helpers/test_constants';
import { shallowMountExtended as shallowMount } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { visitUrl } from '~/lib/utils/url_utility';
import IssuableItem from '~/issuable/list/components/issuable_item.vue';
import WorkItemTypeIcon from '~/work_items/components/work_item_type_icon.vue';
import WorkItemRelationshipIcons from '~/work_items/components/shared/work_item_relationship_icons.vue';
import IssuableAssignees from '~/issuable/components/issue_assignees.vue';
import { localeDateFormat } from '~/lib/utils/datetime/locale_dateformat';
import { WORK_ITEM_TYPE_NAME_ISSUE } from '~/work_items/constants';
import workItemLinkedItemsSlimQuery from '~/work_items/graphql/work_items_linked_items_slim.query.graphql';
import { mockBlockedByLinkedItem as mockLinkedItems } from 'jest/work_items/mock_data';
import { mockIssuable, mockDraftIssuable, mockRegularLabel } from '../mock_data';

Vue.use(VueApollo);

const defaultWorkItemConfig = {
  useIssueView: false,
  isIncidentManagement: false,
  isServiceDesk: false,
};

const mockWorkItemConfigGetter = jest.fn(() => defaultWorkItemConfig);

const createComponent = ({
  hasScopedLabelsFeature = false,
  issuableSymbol = '#',
  issuable = mockIssuable,
  showCheckbox = true,
  slots = {},
  showWorkItemTypeIcon = false,
  isActive = false,
  preventRedirect = false,
  fullPath = 'gitlab-org/issuable-project-path',
  hiddenMetadataKeys = [],
  provide = {},
} = {}) =>
  shallowMount(IssuableItem, {
    propsData: {
      hasScopedLabelsFeature,
      issuableSymbol,
      issuable,
      showDiscussions: true,
      showCheckbox,
      showWorkItemTypeIcon,
      isActive,
      preventRedirect,
      fullPath,
      hiddenMetadataKeys,
    },
    slots,
    stubs: {
      GlSprintf,
      WorkItemRelationshipIcons,
      WorkItemPrefetch: {
        template: `<div data-testid="issuable-prefetch-trigger"><slot :prefetchWorkItem="() => {}" :clearPrefetching="() => {}"></slot></div>`,
      },
    },
    apolloProvider: createMockApollo([
      [workItemLinkedItemsSlimQuery, jest.fn().mockResolvedValue({ data: { namespace: null } })],
    ]),
    provide,
  });

const MOCK_GITLAB_URL = TEST_HOST;

jest.mock('~/lib/utils/url_utility', () => {
  const actual = jest.requireActual('~/lib/utils/url_utility');
  return {
    ...actual,
    visitUrl: jest.fn(),
  };
});

describe('IssuableItem', () => {
  // The mock data is dependent that this is after our default date
  useFakeDate(2020, 11, 11);

  const mockLabels = mockIssuable.labels.nodes;
  const mockAuthor = mockIssuable.author;
  let wrapper;

  const findTimestampWrapper = () => wrapper.findByTestId('issuable-timestamp');
  const findWorkItemTypeIcon = () => wrapper.findComponent(WorkItemTypeIcon);
  const findIssuableItemWrapper = () => wrapper.findByTestId('issuable-item-wrapper');
  const findIssuablePrefetchTrigger = () => wrapper.findByTestId('issuable-prefetch-trigger');
  const findStatusEl = () => wrapper.findByTestId('issuable-status');
  const findRelationshipIcons = () => wrapper.findComponent(WorkItemRelationshipIcons);
  const findIssuableTitleLink = () => wrapper.findByTestId('issuable-title-link');
  const findIssuableCardLinkOverlay = () => wrapper.findByTestId('issuable-card-link-overlay');
  const findDraftStatusBadge = () => wrapper.findComponentByTestId('issuable-draft-status-badge');

  describe('computed', () => {
    describe('author', () => {
      it('returns `issuable.author` reference', () => {
        wrapper = createComponent();

        expect(wrapper.vm.author).toEqual(mockIssuable.author);
      });
    });

    describe('externalAuthor', () => {
      it('returns `externalAuthor` reference', () => {
        wrapper = createComponent();

        expect(wrapper.vm.externalAuthor).toEqual(mockIssuable.externalAuthor);
      });
    });

    describe('authorId', () => {
      describe.each`
        authorId                 | returnValue
        ${1}                     | ${1}
        ${'1'}                   | ${1}
        ${'gid://gitlab/User/1'} | ${1}
        ${'foo'}                 | ${null}
      `('when value of `issuable.author.id` is $authorId', ({ authorId, returnValue }) => {
        beforeEach(async () => {
          wrapper = createComponent({
            issuable: {
              ...mockIssuable,
              author: {
                ...mockAuthor,
                id: authorId,
              },
            },
          });

          await nextTick();
        });

        it('returns the normalized author id', () => {
          expect(wrapper.vm.authorId).toBe(returnValue);
        });
      });
    });

    describe('isIssuableUrlExternal', () => {
      describe.each`
        issuableWebUrl                                            | urlType                    | returnValue
        ${'/gitlab-org/gitlab-test/-/issues/2'}                   | ${'relative'}              | ${false}
        ${`${MOCK_GITLAB_URL}/gitlab-org/gitlab-test/-/issues/1`} | ${'absolute and internal'} | ${false}
        ${'http://jira.atlassian.net/browse/IG-1'}                | ${'external'}              | ${true}
        ${'https://github.com/gitlabhq/gitlabhq/issues/1'}        | ${'external'}              | ${true}
      `('when `issuable.webUrl` is $urlType', ({ issuableWebUrl, returnValue }) => {
        beforeEach(async () => {
          wrapper = createComponent({
            issuable: {
              ...mockIssuable,
              webUrl: issuableWebUrl,
            },
          });

          await nextTick();
        });

        it('returns whether the url is external', () => {
          expect(wrapper.vm.isIssuableUrlExternal).toBe(returnValue);
        });
      });
    });

    describe('labels', () => {
      describe('when `issuable.labels.nodes` is available', () => {
        beforeEach(() => {
          wrapper = createComponent();
        });

        it('returns `issuable.labels.nodes` reference', () => {
          expect(wrapper.vm.labels).toEqual(mockLabels);
        });
      });

      describe('when `issuable.labels` is available', () => {
        beforeEach(async () => {
          wrapper = createComponent({
            issuable: {
              ...mockIssuable,
              labels: mockLabels,
            },
          });

          await nextTick();
        });

        it('returns `issuable.labels` reference', () => {
          expect(wrapper.vm.labels).toEqual(mockLabels);
        });
      });

      describe('when none of `issuable.labels.nodes` or `issuable.labels` are available', () => {
        beforeEach(async () => {
          wrapper = createComponent({
            issuable: {
              ...mockIssuable,
              labels: null,
            },
          });
          await nextTick();
        });

        it('returns empty array', () => {
          expect(wrapper.vm.labels).toEqual([]);
        });
      });
    });

    describe('assignees', () => {
      describe('when issuable.assignees is available', () => {
        beforeEach(() => {
          wrapper = createComponent();
        });

        it('returns `issuable.assignees` reference', () => {
          expect(wrapper.vm.assignees).toStrictEqual(mockIssuable.assignees);
        });
      });

      describe('when features.assignees is present', () => {
        let mockAssignees;

        beforeEach(() => {
          mockAssignees = [mockAuthor];
          wrapper = createComponent({
            issuable: {
              ...mockIssuable,
              assignees: undefined,
              features: {
                assignees: { assignees: { nodes: mockAssignees } },
              },
            },
          });
        });

        it('returns `features.assignees`', () => {
          expect(wrapper.findComponent(IssuableAssignees).props('assignees')).toEqual(
            expect.arrayContaining(mockAssignees),
          );
        });
      });
    });

    describe('timestamp', () => {
      describe('when the issue is open', () => {
        beforeEach(() => {
          wrapper = createComponent();
        });

        it('returns timestamp based on `issuable.updatedAt`', () => {
          expect(findTimestampWrapper().attributes('title')).toBe(
            localeDateFormat.asDateTimeFullWithWeekday.format(mockIssuable.updatedAt),
          );
        });
      });

      describe('when the issue is closed', () => {
        let closedAt;

        beforeEach(() => {
          closedAt = '2020-06-18T11:30:00Z';
          wrapper = createComponent({
            issuable: { ...mockIssuable, closedAt, state: 'closed' },
          });
        });

        it('returns timestamp based on `issuable.closedAt`', () => {
          expect(findTimestampWrapper().attributes('title')).toBe(
            localeDateFormat.asDateTimeFullWithWeekday.format(closedAt),
          );
        });
      });

      describe('when the issue is closed but `issuable.closedAt` is undefined', () => {
        beforeEach(() => {
          wrapper = createComponent({
            issuable: { ...mockIssuable, closedAt: undefined, state: 'closed' },
          });
        });

        it('returns timestamp based on `issuable.updatedAt`', () => {
          expect(findTimestampWrapper().attributes('title')).toBe(
            localeDateFormat.asDateTimeFullWithWeekday.format(mockIssuable.updatedAt),
          );
        });
      });
    });

    describe('formattedTimestamp', () => {
      describe('when the issue is open', () => {
        beforeEach(() => {
          wrapper = createComponent();
        });

        it('returns timeago string based on `issuable.updatedAt`', () => {
          expect(findTimestampWrapper().text()).toContain('updated');
          expect(findTimestampWrapper().text()).toContain('ago');
        });
      });

      describe('when the issue is closed', () => {
        beforeEach(() => {
          wrapper = createComponent({
            issuable: { ...mockIssuable, closedAt: '2020-06-18T11:30:00Z', state: 'closed' },
          });
        });

        it('returns timeago string based on `issuable.closedAt`', () => {
          expect(findTimestampWrapper().text()).toContain('closed');
          expect(findTimestampWrapper().text()).toContain('ago');
        });
      });

      describe('when the issue is closed but `issuable.closedAt` is undefined', () => {
        beforeEach(() => {
          wrapper = createComponent({
            issuable: { ...mockIssuable, closedAt: undefined, state: 'closed' },
          });
        });

        it('returns timeago string based on `issuable.updatedAt`', () => {
          expect(findTimestampWrapper().text()).toContain('updated');
          expect(findTimestampWrapper().text()).toContain('ago');
        });
      });
    });

    describe('showDiscussions', () => {
      describe.each`
        userDiscussionsCount | returnValue
        ${0}                 | ${false}
        ${1}                 | ${true}
        ${undefined}         | ${false}
        ${null}              | ${false}
      `(
        'when issuable.userDiscussionsCount is $userDiscussionsCount',
        ({ userDiscussionsCount, returnValue }) => {
          beforeEach(() => {
            wrapper = createComponent({
              issuableSymbol: '#',
              issuable: {
                ...mockIssuable,
                userDiscussionsCount,
              },
            });
          });

          it('renders the comments only if there are discussions', () => {
            expect(wrapper.findByTestId('issuable-comments').exists()).toBe(returnValue);
          });
        },
      );
    });
  });

  describe('methods', () => {
    describe('labelTitle', () => {
      it.each`
        label               | propWithTitle | returnValue
        ${{ title: 'foo' }} | ${'title'}    | ${'foo'}
        ${{ name: 'foo' }}  | ${'name'}     | ${'foo'}
      `('returns string value of `label.$propWithTitle`', ({ label, returnValue }) => {
        wrapper = createComponent();

        expect(wrapper.vm.labelTitle(label)).toBe(returnValue);
      });
    });

    describe('labelTarget', () => {
      it('returns target string for a provided label param', () => {
        wrapper = createComponent();

        expect(wrapper.vm.labelTarget(mockRegularLabel)).toBe(
          '?label_name[]=Documentation%20Update',
        );
      });
    });
  });

  describe('template', () => {
    describe.each`
      webPath                                 | gitlabWebUrl           | webUrl                        | expectedHref                            | expectedTarget
      ${undefined}                            | ${undefined}           | ${`${MOCK_GITLAB_URL}/issue`} | ${`${MOCK_GITLAB_URL}/issue`}           | ${undefined}
      ${undefined}                            | ${undefined}           | ${'https://jira.com/issue'}   | ${'https://jira.com/issue'}             | ${'_blank'}
      ${undefined}                            | ${'/gitlab-org/issue'} | ${'https://jira.com/issue'}   | ${'/gitlab-org/issue'}                  | ${undefined}
      ${'/gitlab-org/gitlab-test/-/issues/1'} | ${undefined}           | ${'https://jira.com/issue'}   | ${'/gitlab-org/gitlab-test/-/issues/1'} | ${undefined}
      ${'/gitlab-org/gitlab-test/-/issues/1'} | ${'/gitlab-org/issue'} | ${undefined}                  | ${'/gitlab-org/gitlab-test/-/issues/1'} | ${undefined}
      ${'/gitlab-org/gitlab-test/-/issues/1'} | ${undefined}           | ${undefined}                  | ${'/gitlab-org/gitlab-test/-/issues/1'} | ${undefined}
    `(
      'when `gitlabWebUrl` is `$gitlabWebUrl`, webUrl is `$webUrl`, and webPath is `$webPath`',
      ({ webUrl, gitlabWebUrl, webPath, expectedHref, expectedTarget }) => {
        beforeEach(async () => {
          wrapper = createComponent({
            issuable: {
              ...mockIssuable,
              webUrl,
              webPath,
              gitlabWebUrl,
            },
          });

          await nextTick();
        });

        it('renders issuable title correctly', () => {
          const titleEl = wrapper.findByTestId('issuable-title');

          expect(titleEl.exists()).toBe(true);
          expect(titleEl.findComponent(GlLink).attributes('href')).toBe(expectedHref);
          expect(titleEl.findComponent(GlLink).attributes('target')).toBe(expectedTarget);
          expect(titleEl.findComponent(GlLink).text()).toBe(mockIssuable.title);
        });
      },
    );

    describe('when titleHtml contains an anchor tag', () => {
      const titleHtmlWithLink = 'Fix <a href="/issues/1">#1</a> bug';

      it('strips the anchor tag from the title rendered inside the listing link (non-prefetch path)', () => {
        wrapper = createComponent({
          issuable: { ...mockIssuable, titleHtml: titleHtmlWithLink },
          preventRedirect: false,
        });

        const titleLink = wrapper.findByTestId('issuable-title-link');
        expect(titleLink.find('a').exists()).toBe(false);
        expect(titleLink.text()).toContain('#1');
      });

      it('strips the anchor tag from the title rendered inside the listing link (prefetch path)', () => {
        wrapper = createComponent({
          issuable: { ...mockIssuable, titleHtml: titleHtmlWithLink },
          preventRedirect: true,
        });

        const titleLink = wrapper.findByTestId('issuable-title-link');
        expect(titleLink.find('a').exists()).toBe(false);
        expect(titleLink.text()).toContain('#1');
      });
    });

    it('renders checkbox for the `showCheckbox` prop and reflects the `checked` prop', async () => {
      wrapper = createComponent({
        showCheckbox: true,
      });

      await nextTick();

      expect(wrapper.findComponent(GlFormCheckbox).exists()).toBe(true);
      expect(wrapper.findComponent(GlFormCheckbox).attributes('checked')).not.toBeDefined();

      wrapper.setProps({
        checked: true,
      });

      await nextTick();

      expect(wrapper.findComponent(GlFormCheckbox).attributes('checked')).toBe('true');
    });

    describe('when issuable.webUrl is external', () => {
      beforeEach(async () => {
        wrapper = createComponent({
          issuable: {
            ...mockIssuable,
            webUrl: 'http://jira.atlassian.net/browse/IG-1',
          },
        });
        await nextTick();
      });

      it('renders issuable title with `target` set as "_blank"', () => {
        expect(
          wrapper.findByTestId('issuable-title').findComponent(GlLink).attributes('target'),
        ).toBe('_blank');
      });
    });

    describe('when issuable is confidential', () => {
      beforeEach(async () => {
        wrapper = createComponent({
          issuable: {
            ...mockIssuable,
            confidential: true,
          },
        });
        await nextTick();
      });

      it('renders issuable confidential icon', () => {
        const confidentialEl = wrapper.findByTestId('issuable-title').findComponent(GlIcon);

        expect(confidentialEl.exists()).toBe(true);
        expect(confidentialEl.props('name')).toBe('eye-slash');

        const confidentialContainer = wrapper.findByTestId('confidential-icon-container');

        expect(confidentialContainer.attributes('title')).toBe('Confidential');
      });
    });

    describe('when issuable is hidden', () => {
      beforeEach(() => {
        wrapper = createComponent({ issuable: { ...mockIssuable, hidden: true } });
      });

      it('renders spam icon', () => {
        const hiddenIcon = wrapper.findComponent(GlIcon);

        expect(hiddenIcon.props('name')).toBe('spam');

        const hiddenContainer = wrapper.findByTestId('hidden-icon-container');

        expect(hiddenContainer.attributes('title')).toBe(
          'This issue is hidden because its author has been banned.',
        );
        expect(hiddenContainer.attributes('aria-label')).toBe('Hidden');
      });
    });

    it('renders task status', () => {
      wrapper = createComponent();

      const taskStatus = wrapper.findByTestId('task-status');
      const expected = `${mockIssuable.taskCompletionStatus.completedCount} of ${mockIssuable.taskCompletionStatus.count} checklist items completed`;

      expect(taskStatus.text()).toBe(expected);
    });

    it('does not renders work item type icon by default', () => {
      wrapper = createComponent();

      expect(findWorkItemTypeIcon().exists()).toBe(false);
    });

    describe('when showWorkItemTypeIcon is true', () => {
      beforeEach(() => {
        wrapper = createComponent({ showWorkItemTypeIcon: true });
      });

      it('renders work item type icon', () => {
        expect(findWorkItemTypeIcon().props('workItemType')).toBe(mockIssuable.type);
      });
    });

    it('renders issuable reference', () => {
      wrapper = createComponent();

      const referenceEl = wrapper.findByTestId('issuable-reference');

      expect(referenceEl.exists()).toBe(true);
      expect(referenceEl.text()).toBe(`#${mockIssuable.iid}`);
    });

    it('does not enable item prefetching by default', () => {
      wrapper = createComponent();

      expect(findIssuablePrefetchTrigger().exists()).toBe(false);
    });

    it('renders issuable reference via slot', () => {
      wrapper = createComponent({
        issuableSymbol: '#',
        issuable: mockIssuable,
        slots: {
          reference: `
            <b class="js-reference">${mockIssuable.iid}</b>
          `,
        },
      });
      const referenceEl = wrapper.find('.js-reference');

      expect(referenceEl.exists()).toBe(true);
      expect(referenceEl.text()).toBe(`${mockIssuable.iid}`);
    });

    it('renders issuable createdAt info', () => {
      wrapper = createComponent();

      const createdAtEl = wrapper.findByTestId('issuable-created-at');

      expect(createdAtEl.exists()).toBe(true);
      expect(createdAtEl.attributes('title')).toBe(
        localeDateFormat.asDateTimeFullWithWeekday.format(mockIssuable.createdAt),
      );
      expect(createdAtEl.text()).toBe(wrapper.vm.createdAt);
    });

    it('renders issuable author info', () => {
      wrapper = createComponent();

      const authorEl = wrapper.findByTestId('issuable-author');

      expect(authorEl.exists()).toBe(true);
      expect(authorEl.attributes()).toMatchObject({
        'data-user-id': `${wrapper.vm.authorId}`,
        'data-username': mockAuthor.username,
        'data-name': mockAuthor.name,
        'data-avatar-url': mockAuthor.avatarUrl,
        href: mockAuthor.webPath,
      });
      expect(authorEl.text()).toBe(mockAuthor.name);
    });

    it('renders issuable author info via slot', () => {
      wrapper = createComponent({
        issuableSymbol: '#',
        issuable: mockIssuable,
        slots: {
          reference: `
            <span class="js-author">${mockAuthor.name}</span>
          `,
        },
      });
      const authorEl = wrapper.find('.js-author');

      expect(authorEl.exists()).toBe(true);
      expect(authorEl.text()).toBe(mockAuthor.name);
    });

    it('renders issuable external author info via author slot', () => {
      wrapper = createComponent({
        issuableSymbol: '#',
        issuable: { ...mockIssuable, externalAuthor: 'client@example.com' },
      });

      expect(wrapper.findByTestId('external-author').text()).toBe('client@example.com via');
    });

    it('renders timeframe via slot', () => {
      wrapper = createComponent({
        issuableSymbol: '#',
        issuable: mockIssuable,
        slots: {
          timeframe: `
            <b class="js-timeframe">Jan 1, 2020 - Mar 31, 2020</b>
          `,
        },
      });
      const timeframeEl = wrapper.find('.js-timeframe');

      expect(timeframeEl.exists()).toBe(true);
      expect(timeframeEl.text()).toBe('Jan 1, 2020 - Mar 31, 2020');
    });

    it('renders gl-label component for each label present within `issuable` prop', () => {
      wrapper = createComponent();

      const labelsEl = wrapper.findAllComponents(GlLabel);

      expect(labelsEl.exists()).toBe(true);
      expect(labelsEl).toHaveLength(mockLabels.length);
      expect(labelsEl.at(0).props()).toMatchObject({
        backgroundColor: mockLabels[0].color,
        title: mockLabels[0].title,
        description: mockLabels[0].description,
        scoped: false,
        target: wrapper.vm.labelTarget(mockLabels[0]),
      });
    });

    it('passes an empty footer to non-archived labels', () => {
      wrapper = createComponent();

      expect(wrapper.findAllComponents(GlLabel).at(0).props('footer')).toBe('');
    });

    it('passes the "Archived" footer to archived labels', () => {
      wrapper = createComponent({
        issuable: {
          ...mockIssuable,
          labels: { nodes: [{ ...mockLabels[0], archived: true }] },
        },
      });

      expect(wrapper.findAllComponents(GlLabel).at(0).props('footer')).toBe('Archived');
    });

    describe('status', () => {
      it('renders issuable status via slot', () => {
        wrapper = createComponent({
          issuableSymbol: '#',
          issuable: mockIssuable,
          slots: {
            status: `
              <b data-testid="js-status">${mockIssuable.state}</b>
            `,
          },
        });
        const statusEl = wrapper.findByTestId('js-status');

        expect(statusEl.exists()).toBe(true);
        expect(statusEl.text()).toBe(`${mockIssuable.state}`);
      });

      it('renders issuable status as badge', () => {
        const closedMockIssuable = { ...mockIssuable, state: 'closed' };
        wrapper = createComponent({
          issuableSymbol: '#',
          issuable: closedMockIssuable,
          slots: {
            status: closedMockIssuable.state,
          },
        });
        const statusEl = findStatusEl();

        expect(statusEl.findComponent(GlBadge).exists()).toBe(true);
        expect(statusEl.text()).toBe(`${closedMockIssuable.state}`);
      });

      it('renders the mergedAt date as a tooltip of the status badge if the issuable has that value', () => {
        const mergedMockIssuable = {
          ...mockIssuable,
          state: 'merged',
          mergedAt: '2000-01-01T00:00:00Z',
        };
        wrapper = createComponent({
          issuableSymbol: '!',
          issuable: mergedMockIssuable,
          slots: {
            status: mergedMockIssuable.state,
          },
        });
        const statusEl = findStatusEl();
        const statusBadge = statusEl.findComponent(GlBadge);
        const statusBadgeWrapper = statusEl.find('button');

        expect(statusBadge.exists()).toBe(true);
        expect(statusBadgeWrapper.attributes('title')).toBe(
          'Saturday, January 1, 2000 at 12:00:00 AM GMT',
        );
      });

      it('does not render a tooltip if the issuable doesn\t have a mergedAt value', () => {
        const mergedMockIssuable = {
          ...mockIssuable,
          state: 'merged',
        };
        wrapper = createComponent({
          issuableSymbol: '!',
          issuable: mergedMockIssuable,
          slots: {
            status: mergedMockIssuable.state,
          },
        });
        const statusEl = findStatusEl();
        const statusBadge = statusEl.findComponent(GlBadge);
        const statusBadgeWrapper = statusEl.find('button');

        expect(statusBadge.exists()).toBe(true);
        expect(statusBadgeWrapper.attributes('title')).toBe('');
      });

      it('renders issuable status without badge if open', () => {
        wrapper = createComponent({
          issuableSymbol: '#',
          issuable: mockIssuable,
          slots: {
            status: mockIssuable.state,
          },
        });

        const statusEl = findStatusEl();

        expect(statusEl.findComponent(GlBadge).exists()).toBe(false);
        expect(statusEl.text()).toBe(`${mockIssuable.state}`);
      });
    });

    it('renders discussions count', () => {
      wrapper = createComponent();

      const discussionsEl = wrapper.findByTestId('issuable-comments');

      expect(discussionsEl.exists()).toBe(true);

      expect(discussionsEl.findComponent(GlIcon).props('name')).toBe('comments');
      expect(discussionsEl.text()).toBe('2');
    });

    it('renders issuable-assignees component', () => {
      wrapper = createComponent();

      const assigneesEl = wrapper.findComponent(IssuableAssignees);

      expect(assigneesEl.exists()).toBe(true);
      expect(assigneesEl.props()).toMatchObject({
        assignees: mockIssuable.assignees,
        iconSize: 16,
        maxVisible: 4,
      });
    });

    it('renders relationship icons if linked item widget is available', async () => {
      const issuableWithLinkedItems = {
        ...mockIssuable,
        features: { linkedItems: mockLinkedItems },
      };
      wrapper = createComponent({ issuable: issuableWithLinkedItems });
      await waitForPromises();

      expect(findRelationshipIcons().exists()).toBe(true);
    });

    it('renders issuable updatedAt info', () => {
      wrapper = createComponent();

      const timestampEl = wrapper.findByTestId('issuable-timestamp');

      expect(timestampEl.attributes('title')).toBe(
        localeDateFormat.asDateTimeFullWithWeekday.format(mockIssuable.updatedAt),
      );
      expect(timestampEl.find('time').attributes('datetime')).toBe(mockIssuable.updatedAt);
      expect(timestampEl.text()).toContain('updated');
    });

    describe('when issuable is closed', () => {
      it('renders issuable card with a closed style', () => {
        wrapper = createComponent({
          issuable: { ...mockIssuable, closedAt: '2020-12-10', state: 'closed' },
        });

        expect(wrapper.classes()).toContain('closed');
      });

      it('renders issuable closedAt info and does not render updatedAt info', () => {
        const closedAt = '2022-06-18T11:30:00Z';
        wrapper = createComponent({
          issuable: { ...mockIssuable, closedAt, state: 'closed' },
        });

        const timestampEl = wrapper.findByTestId('issuable-timestamp');

        expect(timestampEl.attributes('title')).toBe(
          localeDateFormat.asDateTimeFullWithWeekday.format(closedAt),
        );
        expect(timestampEl.find('time').attributes('datetime')).toBe(closedAt);
        expect(timestampEl.text()).toContain('closed');
      });
    });

    describe('scoped labels', () => {
      describe.each`
        description                                                         | labelPosition | hasScopedLabelsFeature | scoped
        ${'when label is not scoped and there is no scoped_labels feature'} | ${0}          | ${false}               | ${false}
        ${'when label is scoped and there is no scoped_labels feature'}     | ${1}          | ${false}               | ${false}
        ${'when label is not scoped and there is scoped_labels feature'}    | ${0}          | ${true}                | ${false}
        ${'when label is scoped and there is scoped_labels feature'}        | ${1}          | ${true}                | ${true}
      `('$description', ({ hasScopedLabelsFeature, labelPosition, scoped }) => {
        it(`${scoped ? 'renders' : 'does not render'} as scoped label`, () => {
          wrapper = createComponent({ hasScopedLabelsFeature });

          expect(wrapper.findAllComponents(GlLabel).at(labelPosition).props('scoped')).toBe(scoped);
        });
      });
    });

    it('renders link with unique id for issuable', () => {
      wrapper = createComponent({ issuable: { ...mockIssuable, namespace: { fullPath: '' } } });

      expect(findIssuableTitleLink().attributes().id).toBe(
        `listItem-${'gitlab-org/issuable-project-path'}/${getIdFromGraphQLId(mockIssuable.id)}`,
      );
    });

    it('renders link with unique id for work item', () => {
      wrapper = createComponent({
        issuable: { ...mockIssuable, namespace: { fullPath: 'gitlab-org/test-project-path' } },
      });

      expect(findIssuableTitleLink().attributes().id).toBe(
        `listItem-${'gitlab-org/test-project-path'}/${getIdFromGraphQLId(mockIssuable.id)}`,
      );
    });

    describe('when passed hiddenMetadataKeys', () => {
      describe('labels visibility with hiddenMetadataKeys', () => {
        describe('when not in hiddenMetadataKeys', () => {
          beforeEach(() => {
            wrapper = createComponent({
              hiddenMetadataKeys: [],
            });
          });

          it('shows labels', () => {
            const labelsEl = wrapper.findAllComponents(GlLabel);
            expect(labelsEl).toHaveLength(mockLabels.length);
          });
        });

        describe('when "labels" is in hiddenMetadataKeys', () => {
          beforeEach(() => {
            wrapper = createComponent({
              hiddenMetadataKeys: ['labels'],
            });
          });

          it('hides labels', () => {
            const labelsEl = wrapper.findAllComponents(GlLabel);
            expect(labelsEl).toHaveLength(0);
          });
        });
      });

      describe('assignees visibility with hiddenMetadataKeys', () => {
        describe('when not in hiddenMetadataKeys', () => {
          beforeEach(() => {
            wrapper = createComponent({
              hiddenMetadataKeys: [],
            });
          });

          it('shows assignees', () => {
            const assigneesEl = wrapper.findComponent(IssuableAssignees);
            expect(assigneesEl.exists()).toBe(true);
          });
        });

        describe('when "assignee" is in hiddenMetadataKeys', () => {
          beforeEach(() => {
            wrapper = createComponent({
              hiddenMetadataKeys: ['assignee'],
            });
          });

          it('hides assignees', () => {
            const assigneesEl = wrapper.findComponent(IssuableAssignees);
            expect(assigneesEl.exists()).toBe(false);
          });
        });
      });

      describe('blocking relationships visibility with hiddenMetadataKeys', () => {
        describe('when not in hiddenMetadataKeys and conditions are met', () => {
          beforeEach(async () => {
            const issuableWithLinkedItems = {
              ...mockIssuable,
              features: { linkedItems: mockLinkedItems },
              isOpen: true,
              hasBlockingRelationships: true,
            };
            wrapper = createComponent({
              issuable: issuableWithLinkedItems,
              hiddenMetadataKeys: [],
            });
            await waitForPromises();
          });

          it('shows relationship icons', () => {
            expect(findRelationshipIcons().exists()).toBe(true);
          });
        });

        describe('when "blocked" is in hiddenMetadataKeys', () => {
          beforeEach(async () => {
            const issuableWithLinkedItems = {
              ...mockIssuable,
              features: { linkedItems: mockLinkedItems },
              isOpen: true,
              hasBlockingRelationships: true,
            };
            wrapper = createComponent({
              issuable: issuableWithLinkedItems,
              hiddenMetadataKeys: ['blocked'],
            });
            await waitForPromises();
          });

          it('hides relationship icons', () => {
            expect(findRelationshipIcons().exists()).toBe(false);
          });
        });
      });
    });
  });

  describe('when preventing redirect on clicking the link', () => {
    beforeEach(() => {
      window.open = jest.fn();
    });
    it('emits an event on row click', async () => {
      const { id, iid, webUrl, type: workItemType, namespace } = mockIssuable;
      const { fullPath } = namespace;

      wrapper = createComponent({
        preventRedirect: true,
        showCheckbox: false,
      });

      await findIssuableItemWrapper().trigger('click');

      expect(wrapper.emitted('select-issuable')).toEqual([
        [{ id, iid, webUrl, workItemType, fullPath }],
      ]);
    });

    it('includes fullPath in emitted event for work items', async () => {
      const { id, iid, webUrl, type: workItemType } = mockIssuable;
      const fullPath = 'gitlab-org/gitlab';

      wrapper = createComponent({
        preventRedirect: true,
        showCheckbox: false,
        issuable: { ...mockIssuable, namespace: { fullPath } },
      });

      await findIssuableItemWrapper().trigger('click');

      expect(wrapper.emitted('select-issuable')).toEqual([
        [{ id, iid, webUrl, fullPath, workItemType }],
      ]);
    });

    describe('when item is not active', () => {
      beforeEach(() => {
        wrapper = createComponent({
          preventRedirect: true,
        });
      });

      it('does not apply highlighted class', () => {
        expect(findIssuableItemWrapper().classes('!gl-bg-strong')).toBe(false);
      });
    });

    describe('when item is active', () => {
      beforeEach(() => {
        wrapper = createComponent({
          isActive: true,
          preventRedirect: true,
        });
      });

      it('applies highlghted class', () => {
        expect(findIssuableItemWrapper().classes('!gl-bg-strong')).toBe(true);
      });
    });

    it('enables item prefetching', () => {
      wrapper = createComponent({
        preventRedirect: true,
      });

      expect(findIssuablePrefetchTrigger().exists()).toBe(true);
    });

    describe('when redirection is allowed and checkbox is hidden', () => {
      beforeEach(() => {
        wrapper = createComponent({
          preventRedirect: false,
          showCheckbox: false,
        });
      });

      it('keeps card without link overlay', () => {
        expect(findIssuableCardLinkOverlay().exists()).toBe(false);
      });
    });

    describe('when redirect is prevented and checkbox is hidden', () => {
      beforeEach(() => {
        wrapper = createComponent({
          preventRedirect: true,
          showCheckbox: false,
        });
      });

      it('wraps card with anchor element pointing to issuable URL', () => {
        expect(findIssuableCardLinkOverlay().exists()).toBe(true);
        expect(findIssuableCardLinkOverlay().element.tagName).toBe('A');
        expect(findIssuableCardLinkOverlay().attributes('href')).toBe(mockIssuable.webUrl);
      });
    });
  });

  describe('when item has useIssueView config set to true', () => {
    const fullPath = 'gitlab-org/gitlab';

    it('uses redirect on row click', async () => {
      mockWorkItemConfigGetter.mockReturnValue({
        ...defaultWorkItemConfig,
        useIssueView: true,
      });

      wrapper = createComponent({
        preventRedirect: true,
        showCheckbox: false,
        issuable: { ...mockIssuable, namespace: { fullPath } },
        provide: {
          getWorkItemTypeConfiguration: mockWorkItemConfigGetter,
        },
      });

      await findIssuableItemWrapper().trigger('click');

      expect(wrapper.emitted('select-issuable')).not.toBeDefined();
      expect(visitUrl).toHaveBeenCalledWith(mockIssuable.webUrl);
    });
  });

  describe('when the list has no full path', () => {
    beforeEach(() => {
      wrapper = createComponent({ fullPath: '', showCheckbox: false });
    });

    describe('when the title is clicked', () => {
      beforeEach(() => {
        wrapper
          .findComponentByTestId('issuable-title-link')
          .vm.$emit('click', new MouseEvent('click'));
      });

      it('visits the issuable URL once', () => {
        expect(visitUrl).toHaveBeenCalledTimes(1);
        expect(visitUrl).toHaveBeenCalledWith(mockIssuable.webUrl);
      });
    });
  });

  it('renders draft status for draft merge requests', () => {
    // Note: this is gated by the `showMergeRequestStatusDraft` feature flag currently
    wrapper = createComponent({
      issuable: mockDraftIssuable,
      provide: {
        glFeatures: {
          showMergeRequestStatusDraft: true,
        },
      },
    });

    expect(findDraftStatusBadge().exists()).toBe(true);
    expect(findDraftStatusBadge().props()).toMatchObject({
      state: 'opened',
      isDraft: true,
      issuableType: 'merge_request',
    });
  });

  describe('Navigation guards for issues and work items SPA', () => {
    describe('when useIssueView is true', () => {
      beforeEach(async () => {
        mockWorkItemConfigGetter.mockReturnValue({
          ...defaultWorkItemConfig,
          useIssueView: true,
        });

        wrapper = createComponent({
          preventRedirect: true,
          showCheckbox: false,
          issuable: {
            ...mockIssuable,
            workItemType: { name: WORK_ITEM_TYPE_NAME_ISSUE },
          },
          provide: {
            getWorkItemTypeConfiguration: mockWorkItemConfigGetter,
          },
        });

        await findIssuableItemWrapper().trigger('click');
      });

      it('does not open in drawer for an issue', () => {
        expect(wrapper.emitted('select-issuable')).not.toBeDefined();
      });
    });
  });
});
