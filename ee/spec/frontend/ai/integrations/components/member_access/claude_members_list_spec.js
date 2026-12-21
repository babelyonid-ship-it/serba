import Vue from 'vue';
import VueApollo from 'vue-apollo';
import {
  GlAlert,
  GlAvatarLabeled,
  GlEmptyState,
  GlFilteredSearch,
  GlFormCheckbox,
  GlKeysetPagination,
  GlTable,
} from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import setWindowLocation from 'helpers/set_window_location_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import ClaudeMembersList from 'ee/ai/integrations/components/member_access/claude_members_list.vue';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

const GROUP_PATH = 'my-group';
const CURRENT_USER_ID = 1;

const member = (
  id,
  { name = `Member ${id}`, access = 'ENABLED', connection = 'CONNECTED' } = {},
) => ({
  __typename: 'AiConnectorUser',
  access,
  connection,
  user: {
    __typename: 'UserCore',
    id: `gid://gitlab/User/${id}`,
    name,
    username: `member${id}`,
    avatarUrl: `/avatar${id}.png`,
    webPath: `/member${id}`,
  },
});

const SELF = member(CURRENT_USER_ID, { name: 'Olivia Owner' });
const ENABLED_MEMBER = member(2);
const DISABLED_MEMBER = member(3, { access: 'DISABLED', connection: 'NOT_CONNECTED' });

const page = (nodes, pageInfo = {}) => ({
  __typename: 'AiConnectorUserConnection',
  nodes,
  pageInfo: {
    __typename: 'PageInfo',
    hasNextPage: false,
    hasPreviousPage: false,
    startCursor: 'start',
    endCursor: 'end',
    ...pageInfo,
  },
});

describe('ClaudeMembersList', () => {
  let wrapper;
  let membersResolver;

  const createComponent = ({ props = {}, resolver } = {}) => {
    membersResolver =
      resolver ?? jest.fn().mockResolvedValue(page([SELF, ENABLED_MEMBER, DISABLED_MEMBER]));
    const { apolloProvider } = createControlledMockApollo([], {
      Query: { claudeMembers: membersResolver },
    });

    wrapper = mountExtended(ClaudeMembersList, {
      apolloProvider,
      propsData: { groupFullPath: GROUP_PATH, ...props },
    });
  };

  const lastVariables = () => membersResolver.mock.calls.at(-1)[1];
  const findSearch = () => wrapper.findComponent(GlFilteredSearch);
  const findTable = () => wrapper.findComponent(GlTable);
  const findRows = () => wrapper.findAllByTestId('claude-member-row');
  const findRow = (index) => findRows().at(index);
  const findInRow = (index, testId) => findRow(index).find(`[data-testid="${testId}"]`);
  const findRowCheckbox = (index) => findRow(index).findComponent(GlFormCheckbox);
  const findSelectAll = () => findTable().find('thead').findComponent(GlFormCheckbox);
  const findBulkBar = () => wrapper.findByTestId('claude-members-bulk-bar');
  const findBulkEnable = () => wrapper.findByTestId('claude-members-bulk-enable');
  const findBulkDisable = () => wrapper.findByTestId('claude-members-bulk-disable');
  const findPagination = () => wrapper.findComponent(GlKeysetPagination);
  const findError = () => wrapper.findComponent(GlAlert);
  const findEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findSkeleton = () => wrapper.findByTestId('claude-members-skeleton');
  const columnLabels = () =>
    findTable()
      .findAll('thead th')
      .wrappers.map((th) => th.text());

  const isBlocked = (button) => button.attributes('aria-disabled') === 'true';
  const barValue = () =>
    findSearch()
      .props('value')
      .filter(({ value }) => value.data)
      .map(({ type, value }) => ({ type, value }));
  const submitSearch = async (tokens) => {
    findSearch().vm.$emit(
      'input',
      tokens.map((token) =>
        typeof token === 'string'
          ? { type: 'filtered-search-term', value: { data: token } }
          : token,
      ),
    );
    findSearch().vm.$emit('submit', tokens);
    await waitForPromises();
  };
  const lastSelection = () => wrapper.emitted('select').at(-1)[0];

  beforeEach(() => {
    window.gon = { current_user_id: CURRENT_USER_ID };
    setWindowLocation('?tab=connected-users');
  });

  describe('while the first page loads', () => {
    beforeEach(() => {
      createComponent({ resolver: jest.fn(() => new Promise(() => {})) });
    });

    it('shows a skeleton', () => {
      expect(findSkeleton().exists()).toBe(true);
    });

    it('shows no table, empty state or pagination', () => {
      expect(findTable().exists()).toBe(false);
      expect(findEmptyState().exists()).toBe(false);
      expect(findPagination().exists()).toBe(false);
    });

    it('asks for the first page of the group by name', () => {
      expect(lastVariables()).toEqual({
        fullPath: GROUP_PATH,
        search: null,
        access: null,
        connection: null,
        sort: 'USER_FULL_NAME_ASC',
        first: 20,
        last: null,
        after: null,
        before: null,
      });
    });
  });

  describe('with members loaded', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('shows a row for each member in the order the API returned', () => {
      expect(
        wrapper.findAllComponents(GlAvatarLabeled).wrappers.map((avatar) => avatar.props()),
      ).toMatchObject([
        { label: 'Olivia Owner', subLabel: '@member1', src: '/avatar1.png', entityId: 1 },
        { label: 'Member 2', subLabel: '@member2', src: '/avatar2.png', entityId: 2 },
        { label: 'Member 3', subLabel: '@member3', src: '/avatar3.png', entityId: 3 },
      ]);
    });

    it('links each member to their profile', () => {
      expect(findInRow(1, 'claude-member-user').attributes('href')).toBe('/member2');
    });

    it('names the table for screen readers', () => {
      expect(findTable().find('caption').text()).toBe('Members and their Claude access');
    });

    it('removes the skeleton', () => {
      expect(findSkeleton().exists()).toBe(false);
    });

    it('marks only a member whose access is disabled', () => {
      expect(findInRow(1, 'claude-member-access-disabled').exists()).toBe(false);
      expect(findInRow(2, 'claude-member-access-disabled').text()).toBe('Access disabled');
    });

    it('marks only the current user', () => {
      expect(findInRow(0, 'claude-member-self').text()).toBe("It's you");
      expect(findInRow(1, 'claude-member-self').exists()).toBe(false);
    });

    it('shows the connection of each member', () => {
      expect(
        wrapper.findAllByTestId('claude-member-connection').wrappers.map((cell) => cell.text()),
      ).toEqual(['Connected', 'Connected', 'Not connected']);
    });

    it('offers the access and connection filters', () => {
      expect(
        findSearch()
          .props('availableTokens')
          .map(({ type, options }) => [type, options.map(({ value }) => value)]),
      ).toEqual([
        ['access', ['ENABLED', 'DISABLED']],
        ['connection', ['CONNECTED', 'NOT_CONNECTED']],
      ]);
    });

    it('shows no pagination for a single page', () => {
      expect(findPagination().exists()).toBe(false);
    });

    it('shows no bulk actions with nothing selected', () => {
      expect(findBulkBar().exists()).toBe(false);
      expect(wrapper.findByTestId('claude-members-selection-status').text()).toBe('');
    });

    describe('row actions', () => {
      it('offers to disable a member whose access is enabled', async () => {
        await findInRow(1, 'claude-member-disable').trigger('click');

        expect(wrapper.emitted('disable')).toEqual([[[ENABLED_MEMBER]]]);
        expect(findInRow(1, 'claude-member-enable').exists()).toBe(false);
      });

      it('offers to enable a member whose access is disabled', async () => {
        await findInRow(2, 'claude-member-enable').trigger('click');

        expect(wrapper.emitted('enable')).toEqual([[[DISABLED_MEMBER]]]);
        expect(findInRow(2, 'claude-member-disable').exists()).toBe(false);
      });

      it('offers the current user no working action, and says why on a button that takes focus', async () => {
        const action = findInRow(0, 'claude-member-self-action');
        await action.trigger('click');

        expect(action.attributes()).toMatchObject({
          title: "You can't disable your own access.",
          'aria-disabled': 'true',
        });
        expect(action.attributes('disabled')).toBeUndefined();
        expect(wrapper.emitted('disable')).toBeUndefined();
        expect(findInRow(0, 'claude-member-disable').exists()).toBe(false);
      });

      it('does not let the current user select their own row', () => {
        expect(findRowCheckbox(0).props('disabled')).toBe(true);
        expect(findRowCheckbox(1).props('disabled')).toBe(false);
      });
    });

    describe('when a row is selected', () => {
      beforeEach(() => {
        findRowCheckbox(1).vm.$emit('change', true);
      });

      it('adds the member to the selection', () => {
        expect(lastSelection()).toEqual([ENABLED_MEMBER]);
      });
    });

    describe('when every row on the page is selected', () => {
      beforeEach(() => {
        findSelectAll().vm.$emit('change', true);
      });

      it('selects every member but the current user', () => {
        expect(lastSelection()).toEqual([ENABLED_MEMBER, DISABLED_MEMBER]);
      });
    });

    describe('when the sort direction changes', () => {
      beforeEach(async () => {
        membersResolver.mockResolvedValue(page([ENABLED_MEMBER, SELF, DISABLED_MEMBER]));
        findTable().vm.$emit('sort-changed', { sortBy: 'user', sortDesc: true });
        await waitForPromises();
      });

      it('asks the API for the other direction', () => {
        expect(lastVariables()).toMatchObject({ sort: 'USER_FULL_NAME_DESC', after: null });
      });

      it('leaves the order of the rows to the API', () => {
        expect(findTable().props()).toMatchObject({ sortBy: 'user', sortDesc: true });
        expect(
          findRows().wrappers.map((row) => row.findComponent(GlAvatarLabeled).props('label')),
        ).toEqual(['Member 2', 'Olivia Owner', 'Member 3']);
      });

      it('keeps the direction in the address', () => {
        expect(window.location.search).toBe('?tab=connected-users&sort=user_full_name_desc');
      });

      describe('and then changes back', () => {
        beforeEach(async () => {
          findTable().vm.$emit('sort-changed', { sortBy: 'user', sortDesc: false });
          await waitForPromises();
        });

        it('drops the direction from the address', () => {
          expect(findTable().props('sortDesc')).toBe(false);
          expect(window.location.search).toBe('?tab=connected-users');
        });
      });
    });

    describe('when a search is submitted', () => {
      beforeEach(async () => {
        await submitSearch([
          { type: 'access', value: { data: 'DISABLED', operator: '=' } },
          { type: 'connection', value: { data: 'NOT_CONNECTED', operator: '=' } },
          ' ada byron ',
          '   ',
        ]);
      });

      it('asks the API for the matching members', () => {
        expect(lastVariables()).toMatchObject({
          search: 'ada byron',
          access: 'DISABLED',
          connection: 'NOT_CONNECTED',
        });
      });

      it('keeps the search in the address, next to the tab', () => {
        expect(window.location.search).toBe(
          '?tab=connected-users&search=ada+byron&access=disabled&connection=not_connected',
        );
      });

      it('clears the selection', () => {
        expect(lastSelection()).toEqual([]);
      });

      describe('and then cleared', () => {
        beforeEach(async () => {
          findSearch().vm.$emit('clear');
          await waitForPromises();
        });

        it('removes the search from the address', () => {
          expect(window.location.search).toBe('?tab=connected-users');
        });

        it('empties the search bar', () => {
          expect(barValue()).toEqual([]);
        });
      });
    });
  });

  describe('with members selected', () => {
    const createWithSelection = async (selected, props = {}) => {
      createComponent({ props: { selected, ...props } });
      await waitForPromises();
    };

    describe('with one enabled and one disabled member', () => {
      beforeEach(() => createWithSelection([ENABLED_MEMBER, DISABLED_MEMBER]));

      it('shows how many are selected, also to screen readers', () => {
        expect(wrapper.findByTestId('claude-members-selected-count').text()).toBe(
          '2 members selected',
        );
        expect(wrapper.findByTestId('claude-members-selection-status').text()).toBe(
          '2 members selected',
        );
        expect(wrapper.findByTestId('claude-members-selection-status').attributes('role')).toBe(
          'status',
        );
      });

      it('checks their rows and the page checkbox', () => {
        expect(findRowCheckbox(0).props('checked')).toBe(false);
        expect(findRowCheckbox(1).props('checked')).toBe(true);
        expect(findSelectAll().props()).toMatchObject({ checked: true, indeterminate: false });
      });

      it('enables only the disabled members', async () => {
        await findBulkEnable().trigger('click');

        expect(wrapper.emitted('enable')).toEqual([[[DISABLED_MEMBER]]]);
      });

      it('disables only the enabled members', async () => {
        await findBulkDisable().trigger('click');

        expect(wrapper.emitted('disable')).toEqual([[[ENABLED_MEMBER]]]);
      });

      it('clears the selection', async () => {
        await wrapper.findByTestId('claude-members-clear-selection').trigger('click');

        expect(lastSelection()).toEqual([]);
      });

      it('removes a member whose row is unchecked', () => {
        findRowCheckbox(1).vm.$emit('change', false);

        expect(lastSelection()).toEqual([DISABLED_MEMBER]);
      });

      it('shows no limit message', () => {
        expect(wrapper.findByTestId('claude-members-limit').exists()).toBe(false);
      });
    });

    describe('with one member of the page', () => {
      beforeEach(() => createWithSelection([ENABLED_MEMBER]));

      it('shows the singular count', () => {
        expect(wrapper.findByTestId('claude-members-selected-count').text()).toBe(
          '1 member selected',
        );
      });

      it('shows the page checkbox as partly checked', () => {
        expect(findSelectAll().props()).toMatchObject({ checked: false, indeterminate: true });
      });

      it('offers no enable action, because nobody selected is disabled', () => {
        expect(isBlocked(findBulkEnable())).toBe(true);
        expect(isBlocked(findBulkDisable())).toBe(false);
      });
    });

    describe('with only a disabled member', () => {
      beforeEach(() => createWithSelection([DISABLED_MEMBER]));

      it('offers no disable action', () => {
        expect(isBlocked(findBulkDisable())).toBe(true);
        expect(isBlocked(findBulkEnable())).toBe(false);
      });
    });

    describe('with a member of another page', () => {
      const otherPageMember = member(40);

      beforeEach(() => createWithSelection([otherPageMember, ENABLED_MEMBER]));

      it.each([
        [false, [otherPageMember]],
        [true, [otherPageMember, ENABLED_MEMBER, DISABLED_MEMBER]],
      ])('keeps that member with the page checkbox set to %s', (checked, expected) => {
        findSelectAll().vm.$emit('change', checked);

        expect(lastSelection()).toEqual(expected);
      });
    });

    const members = (count, options) =>
      Array.from({ length: count }, (_, index) => member(index + 1000 * count, options));

    describe.each([
      [100, false],
      [101, true],
    ])('with %d enabled members', (count, overLimit) => {
      beforeEach(() => createWithSelection(members(count)));

      it(`${overLimit ? 'blocks' : 'allows'} the disable action`, () => {
        expect(isBlocked(findBulkDisable())).toBe(overLimit);
        expect(wrapper.findByTestId('claude-members-limit').exists()).toBe(overLimit);
      });
    });

    describe('with fewer than the limit for each action, and more in total', () => {
      beforeEach(() =>
        createWithSelection([...members(60), ...members(61, { access: 'DISABLED' })]),
      );

      it('allows both actions, because each sends only its own members', () => {
        expect(isBlocked(findBulkEnable())).toBe(false);
        expect(isBlocked(findBulkDisable())).toBe(false);
        expect(wrapper.findByTestId('claude-members-limit').exists()).toBe(false);
      });
    });

    describe('with more disabled members than the limit, and one enabled', () => {
      beforeEach(() =>
        createWithSelection([ENABLED_MEMBER, ...members(101, { access: 'DISABLED' })]),
      );

      it('says how many members one action can change', () => {
        expect(wrapper.findByTestId('claude-members-limit').text()).toBe(
          'You can change access for up to 100 members at a time.',
        );
      });

      it('blocks only the enable action', () => {
        expect(isBlocked(findBulkEnable())).toBe(true);
        expect(isBlocked(findBulkDisable())).toBe(false);
      });
    });

    describe('while an action is running', () => {
      beforeEach(() => createWithSelection([ENABLED_MEMBER, DISABLED_MEMBER], { busy: true }));

      it('blocks the bulk and the row actions', () => {
        expect(isBlocked(findBulkEnable())).toBe(true);
        expect(isBlocked(findBulkDisable())).toBe(true);
        expect(isBlocked(findInRow(1, 'claude-member-disable'))).toBe(true);
        expect(isBlocked(findInRow(2, 'claude-member-enable'))).toBe(true);
      });
    });
  });

  describe('with more than one page', () => {
    beforeEach(async () => {
      createComponent({
        resolver: jest
          .fn()
          .mockResolvedValue(page([ENABLED_MEMBER], { hasNextPage: true, hasPreviousPage: true })),
      });
      await waitForPromises();
    });

    it('asks for the page after the last row', async () => {
      findPagination().vm.$emit('next', 'end');
      await waitForPromises();

      expect(lastVariables()).toMatchObject({ first: 20, last: null, after: 'end', before: null });
    });

    it('asks for the page before the first row', async () => {
      findPagination().vm.$emit('prev', 'start');
      await waitForPromises();

      expect(lastVariables()).toMatchObject({
        first: null,
        last: 20,
        after: null,
        before: 'start',
      });
    });

    it.each([
      ['next', 'prev', { first: null, last: 20, after: null, before: 'start' }],
      ['prev', 'next', { first: 20, last: null, after: 'end', before: null }],
    ])('asks for one direction only after %s and then %s', async (first, second, expected) => {
      const cursors = { next: 'end', prev: 'start' };

      findPagination().vm.$emit(first, cursors[first]);
      await waitForPromises();
      findPagination().vm.$emit(second, cursors[second]);
      await waitForPromises();

      expect(lastVariables()).toMatchObject(expected);
    });

    describe('after moving to the next page', () => {
      beforeEach(async () => {
        findPagination().vm.$emit('next', 'end');
        await waitForPromises();
      });

      it('returns to the first page for a new search', async () => {
        await submitSearch(['ada']);

        expect(lastVariables()).toMatchObject({ search: 'ada', first: 20, after: null });
      });

      it('returns to the first page for a new sort direction', async () => {
        findTable().vm.$emit('sort-changed', { sortBy: 'user', sortDesc: true });
        await waitForPromises();

        expect(lastVariables()).toMatchObject({ first: 20, after: null, before: null });
      });
    });
  });

  describe('with the connection of a member unknown', () => {
    beforeEach(async () => {
      createComponent({
        resolver: jest
          .fn()
          .mockResolvedValue(page([ENABLED_MEMBER, member(5, { connection: 'UNKNOWN' })])),
      });
      await waitForPromises();
    });

    it('explains the unknown connection on a control that takes focus', () => {
      const help = findInRow(1, 'claude-member-connection-help');

      expect(findInRow(1, 'claude-member-connection').text()).toBe('Unknown');
      expect(help.element.tagName).toBe('BUTTON');
      expect(help.attributes()).toMatchObject({
        title: "GitLab can't show this member's connection yet.",
        'aria-label': "GitLab can't show this member's connection yet.",
      });
    });

    it('shows no explanation for a known connection', () => {
      expect(findInRow(0, 'claude-member-connection-help').exists()).toBe(false);
    });
  });

  describe('with the connection of every member unknown', () => {
    let resolver;

    beforeEach(async () => {
      resolver = jest
        .fn()
        .mockResolvedValue(
          page([member(4, { connection: 'UNKNOWN' }), member(5, { connection: 'UNKNOWN' })]),
        );
      createComponent({ resolver });
      await waitForPromises();
    });

    it('hides the connection column', () => {
      expect(columnLabels()).toHaveLength(3);
      expect(columnLabels().join()).not.toContain('Connection');
    });

    it('offers no connection filter', () => {
      expect(
        findSearch()
          .props('availableTokens')
          .map(({ type }) => type),
      ).toEqual(['access']);
    });

    describe('and then a page with a known connection', () => {
      beforeEach(async () => {
        resolver.mockResolvedValue(page([ENABLED_MEMBER]));
        await submitSearch(['member']);
      });

      it('shows the column again', () => {
        expect(columnLabels().join()).toContain('Connection');
      });

      describe('and then a page with every connection unknown again', () => {
        beforeEach(async () => {
          resolver.mockResolvedValue(page([member(6, { connection: 'UNKNOWN' })]));
          await submitSearch(['other']);
        });

        it('keeps the column, so it does not come and go between pages', () => {
          expect(columnLabels().join()).toContain('Connection');
        });
      });

      describe('and then a search that finds nobody', () => {
        beforeEach(async () => {
          resolver.mockResolvedValue(page([]));
          await submitSearch([{ type: 'connection', value: { data: 'CONNECTED', operator: '=' } }]);
        });

        it('keeps the connection filter, so the search can be changed', () => {
          expect(
            findSearch()
              .props('availableTokens')
              .map(({ type }) => type),
          ).toEqual(['access', 'connection']);
        });
      });
    });
  });

  describe('when a search finds nobody', () => {
    beforeEach(async () => {
      setWindowLocation('?search=nobody');
      createComponent({ resolver: jest.fn().mockResolvedValue(page([])) });
      await waitForPromises();
    });

    it('says so instead of showing the table', () => {
      expect(findEmptyState().props()).toMatchObject({
        title: 'No results found',
        description: 'Edit your search and try again.',
      });
      expect(findTable().exists()).toBe(false);
    });

    it('keeps the connection filter, because an empty page says nothing about connections', () => {
      expect(
        findSearch()
          .props('availableTokens')
          .map(({ type }) => type),
      ).toEqual(['access', 'connection']);
    });
  });

  describe('with the access of the current user disabled', () => {
    beforeEach(async () => {
      createComponent({
        resolver: jest
          .fn()
          .mockResolvedValue(page([member(CURRENT_USER_ID, { access: 'DISABLED' })])),
      });
      await waitForPromises();
    });

    it('names the action they cannot take as enabling, not disabling', () => {
      const action = findInRow(0, 'claude-member-self-action');

      expect(action.text()).toBe('Enable access');
      expect(action.attributes('title')).toBe("You can't enable your own access.");
      expect(isBlocked(action)).toBe(true);
    });
  });

  describe('with a member the API returns without a user', () => {
    beforeEach(async () => {
      createComponent({
        resolver: jest.fn().mockResolvedValue(page([{ ...member(9), user: null }, ENABLED_MEMBER])),
      });
      await waitForPromises();
    });

    it('leaves that row out', () => {
      expect(findRows()).toHaveLength(1);
    });
  });

  describe('when the members cannot be loaded', () => {
    let resolver;

    beforeEach(async () => {
      resolver = jest.fn().mockRejectedValue(new Error('boom'));
      createComponent({ resolver });
      await waitForPromises();
    });

    it('shows our own message, not the one from the API', () => {
      expect(findError().text()).toBe('Could not load members. Refresh the page to try again.');
      expect(wrapper.text()).not.toContain('boom');
    });

    it('shows no table and no pagination', () => {
      expect(findTable().exists()).toBe(false);
      expect(findPagination().exists()).toBe(false);
    });

    it('reports the error once', () => {
      expect(Sentry.captureException).toHaveBeenCalledTimes(1);
    });

    it('keeps the search usable, and removes the message once a search works', async () => {
      resolver.mockResolvedValue(page([ENABLED_MEMBER]));
      await submitSearch(['member']);

      expect(findError().exists()).toBe(false);
      expect(findRows()).toHaveLength(1);
    });
  });

  describe('when the address already carries a search', () => {
    beforeEach(async () => {
      setWindowLocation(
        '?tab=connected-users&access=disabled&connection=connected&search=ada&sort=user_full_name_desc',
      );
      createComponent();
      await waitForPromises();
    });

    it('asks the API for that search', () => {
      expect(lastVariables()).toMatchObject({
        search: 'ada',
        access: 'DISABLED',
        connection: 'CONNECTED',
        sort: 'USER_FULL_NAME_DESC',
      });
    });

    it('shows that search in the bar', () => {
      expect(barValue()).toEqual([
        { type: 'access', value: { data: 'DISABLED', operator: '=' } },
        { type: 'connection', value: { data: 'CONNECTED', operator: '=' } },
        { type: 'filtered-search-term', value: { data: 'ada' } },
      ]);
    });
  });

  describe.each([
    ['an access value the filter does not offer', '?access=foo', { access: null }],
    ['the unknown connection', '?connection=unknown', { connection: null }],
    ['a sort the list does not offer', '?sort=access_level_asc', { sort: 'USER_FULL_NAME_ASC' }],
    ['a filter in the array form', '?access[]=disabled', { access: null }],
    ['an address that cannot be decoded', '?utm=%E0%A4%A&search=100%', { search: '100%' }],
    ['a search with an equals sign', '?search=a%3Db', { search: 'a=b' }],
  ])('when the address carries %s', (_, search, expected) => {
    beforeEach(async () => {
      setWindowLocation(search);
      createComponent();
      await waitForPromises();
    });

    it('asks the API only for what the list offers', () => {
      expect(lastVariables()).toMatchObject(expected);
      expect(findRows()).toHaveLength(3);
    });
  });

  describe('when the address carries a filter in the array form and a search is submitted', () => {
    beforeEach(async () => {
      setWindowLocation('?access[]=disabled&connection[]=connected');
      createComponent();
      await waitForPromises();
      await submitSearch([{ type: 'access', value: { data: 'ENABLED', operator: '=' } }]);
    });

    it('leaves only the submitted filter in the address', () => {
      expect(window.location.search).toBe('?access=enabled');
    });
  });

  describe('with a name that has special characters', () => {
    const special = member(7, { name: "Seán O'Brien & Co" });

    beforeEach(async () => {
      createComponent({
        resolver: jest
          .fn()
          .mockResolvedValue(
            page([special, { ...member(8, { name: 'A <b>' }), access: 'DISABLED' }]),
          ),
      });
      await waitForPromises();
    });

    it('names the member as written on the checkbox and on the action', () => {
      expect(findRow(0).text()).toContain("Select Seán O'Brien & Co");
      expect(findInRow(0, 'claude-member-disable').attributes('aria-label')).toBe(
        "Disable access for Seán O'Brien & Co",
      );
      expect(findInRow(1, 'claude-member-enable').attributes('aria-label')).toBe(
        'Enable access for A <b>',
      );
    });
  });

  describe('with only the current user on the page', () => {
    beforeEach(async () => {
      createComponent({ resolver: jest.fn().mockResolvedValue(page([SELF])) });
      await waitForPromises();
    });

    it('offers nothing to select', () => {
      expect(findSelectAll().props()).toMatchObject({ disabled: true, checked: false });
    });
  });

  describe('with a connection value the list does not know', () => {
    beforeEach(async () => {
      createComponent({
        resolver: jest.fn().mockResolvedValue(page([member(6, { connection: 'PENDING' })])),
      });
      await waitForPromises();
    });

    it('shows the value as it came', () => {
      expect(findInRow(0, 'claude-member-connection').text()).toBe('PENDING');
    });
  });

  describe('with filter values that were typed instead of picked', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
      await submitSearch([
        { type: 'access', value: { data: 'foo', operator: '=' } },
        { type: 'connection', value: { data: 'UNKNOWN', operator: '=' } },
        { type: 'access', value: { data: null, operator: '=' } },
        'ada',
      ]);
    });

    it('leaves them out of the request and the address', () => {
      expect(lastVariables()).toMatchObject({ search: 'ada', access: null, connection: null });
      expect(window.location.search).toBe('?tab=connected-users&search=ada');
    });

    it('leaves them out of the bar, which shows only what was applied', () => {
      expect(barValue()).toEqual([{ type: 'filtered-search-term', value: { data: 'ada' } }]);
    });
  });

  describe('while another page loads', () => {
    beforeEach(async () => {
      const resolver = jest
        .fn()
        .mockResolvedValueOnce(page([ENABLED_MEMBER], { hasNextPage: true }))
        .mockReturnValue(new Promise(() => {}));
      createComponent({ resolver });
      await waitForPromises();
      findPagination().vm.$emit('next', 'end');
      await waitForPromises();
    });

    it('keeps the table instead of going back to the skeleton', () => {
      expect(findSkeleton().exists()).toBe(false);
      expect(findTable().exists()).toBe(true);
    });

    it('marks the table as busy', () => {
      expect(findTable().attributes('aria-busy')).toBe('true');
    });

    it('does not count the loading row as a member', () => {
      expect(findRows()).toHaveLength(0);
    });
  });

  describe('once a page has loaded', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('no longer marks the table as busy', () => {
      expect(findTable().attributes('aria-busy')).toBe('false');
    });
  });

  describe('on the last page', () => {
    beforeEach(async () => {
      createComponent({
        resolver: jest.fn().mockResolvedValue(page([ENABLED_MEMBER], { hasPreviousPage: true })),
      });
      await waitForPromises();
    });

    it('keeps the pagination, so the way back stays', () => {
      expect(findPagination().props()).toMatchObject({
        hasPreviousPage: true,
        hasNextPage: false,
        startCursor: 'start',
        endCursor: 'end',
      });
    });
  });

  describe('while a search that follows an empty one loads', () => {
    beforeEach(async () => {
      setWindowLocation('?search=nobody');
      const resolver = jest
        .fn()
        .mockResolvedValueOnce(page([]))
        .mockReturnValue(new Promise(() => {}));
      createComponent({ resolver });
      await waitForPromises();
      await submitSearch(['ada']);
    });

    it('does not say that nothing was found', () => {
      expect(findEmptyState().exists()).toBe(false);
    });
  });

  describe('when the address carries a search with spaces around it', () => {
    beforeEach(async () => {
      setWindowLocation('?search=%20ada%20');
      createComponent();
      await waitForPromises();
    });

    it('asks the API for the word alone', () => {
      expect(lastVariables()).toMatchObject({ search: 'ada' });
    });
  });

  describe('when a search and a sort are applied one after the other', () => {
    let entries;

    beforeEach(async () => {
      createComponent();
      await waitForPromises();
      entries = window.history.length;

      await submitSearch(['ada']);
      findTable().vm.$emit('sort-changed', { sortBy: 'user', sortDesc: true });
      await waitForPromises();
    });

    it('replaces the address instead of adding entries to the history', () => {
      expect(window.location.search).toContain('search=ada');
      expect(window.history).toHaveLength(entries);
    });
  });

  describe('when another page cannot be loaded', () => {
    beforeEach(async () => {
      const resolver = jest
        .fn()
        .mockResolvedValueOnce(page([ENABLED_MEMBER], { hasNextPage: true }))
        .mockRejectedValue(new Error('boom'));
      createComponent({ resolver });
      await waitForPromises();
      findPagination().vm.$emit('next', 'end');
      await waitForPromises();
    });

    it('shows the message without the table or the pagination', () => {
      expect(findError().exists()).toBe(true);
      expect(findTable().exists()).toBe(false);
      expect(findPagination().exists()).toBe(false);
    });
  });
});
