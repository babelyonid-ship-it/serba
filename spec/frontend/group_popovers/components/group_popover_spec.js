import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlAvatarLabeled, GlPopover } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import GroupPopover from '~/group_popovers/components/group_popover.vue';
import groupPopoverQuery from '~/group_popovers/components/group_popover.query.graphql';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

const buildUser = (i) => ({
  id: `gid://gitlab/User/${i}`,
  name: `User ${i}`,
  avatarUrl: `/avatar/${i}.png`,
  webPath: `/user${i}`,
  __typename: 'UserCore',
});

const buildAccessLevel = (integerValue) => ({ integerValue, __typename: 'AccessLevel' });

const buildMembers = (length, { count = length, invites = 0, minimalAccess = 0 } = {}) => ({
  count,
  nodes: [
    ...Array.from({ length }, (_, i) => ({
      id: `gid://gitlab/GroupMember/${i + 1}`,
      accessLevel: buildAccessLevel(30),
      user: buildUser(i + 1),
      __typename: 'GroupMember',
    })),
    ...Array.from({ length: invites }, (_, i) => ({
      id: `gid://gitlab/GroupMember/${length + i + 1}`,
      accessLevel: buildAccessLevel(30),
      user: null,
      __typename: 'GroupMember',
    })),
    ...Array.from({ length: minimalAccess }, (_, i) => ({
      id: `gid://gitlab/GroupMember/${length + invites + i + 1}`,
      accessLevel: buildAccessLevel(5),
      user: buildUser(length + invites + i + 1),
      __typename: 'GroupMember',
    })),
  ],
});

const groupResponse = (members, { mentionsDisabled = false } = {}) => ({
  data: {
    groups: {
      nodes: [
        {
          id: 'gid://gitlab/Group/22',
          fullName: 'Infra / Transport',
          fullPath: 'infra/transport',
          avatarUrl: null,
          mentionsDisabled,
          groupMembersCount: members ? members.count : 14,
          groupMembers: members
            ? { nodes: members.nodes, __typename: 'GroupMemberConnection' }
            : null,
          __typename: 'Group',
        },
      ],
      __typename: 'GroupConnection',
    },
  },
});

const noMembersAccessResponse = {
  ...groupResponse(null),
  errors: [
    {
      message:
        "The resource that you are attempting to access does not exist or you don't have permission to perform this action",
      path: ['groups', 'nodes', 0, 'groupMembers'],
    },
  ],
};

describe('GroupPopover', () => {
  let wrapper;
  let target;
  let queryHandler;

  const findHeader = () => wrapper.findComponent(GlAvatarLabeled);
  const findMembers = () => wrapper.findByTestId('group-popover-members');
  const findMore = () => wrapper.findByTestId('group-popover-more');
  const findMembersLink = () => wrapper.findByTestId('group-popover-members-link');

  const createComponent = (
    handler = jest.fn().mockResolvedValue(groupResponse(buildMembers(0))),
  ) => {
    queryHandler = handler;
    wrapper = mountExtended(GroupPopover, {
      apolloProvider: createMockApollo([[groupPopoverQuery, queryHandler]]),
      propsData: { target, groupId: '22', groupName: 'Transport', show: true },
    });
  };

  const createWithMembers = async (groupMembers, options) => {
    createComponent(jest.fn().mockResolvedValue(groupResponse(groupMembers, options)));
    await waitForPromises();
  };

  beforeEach(() => {
    window.gon = { ...window.gon, relative_url_root: '' };
    target = document.createElement('a');
    document.body.appendChild(target);
  });

  afterEach(() => {
    target.remove();
  });

  it('shows a skeleton loader while it loads', () => {
    createComponent();

    expect(wrapper.findByTestId('group-popover-loading').exists()).toBe(true);
    expect(wrapper.findComponent(GlPopover).props('target')).toBe(target);
  });

  it('queries the group and one page of its direct members', async () => {
    createComponent();
    await waitForPromises();

    expect(queryHandler).toHaveBeenCalledWith({
      id: 'gid://gitlab/Group/22',
      first: 6,
      countLimit: 1000,
    });
  });

  describe('with more members than avatars', () => {
    beforeEach(async () => {
      await createWithMembers(buildMembers(6, { count: 9 }));
    });

    it('shows the group', () => {
      expect(findHeader().props()).toMatchObject({
        label: 'Infra / Transport',
        subLabel: '@infra/transport',
        entityId: 22,
      });
    });

    it('shows the number of direct members in the link', () => {
      expect(findMembersLink().text()).toBe('View 9 direct members');
    });

    it('links each avatar to its user', () => {
      const links = findMembers().findAll('a');

      expect(links).toHaveLength(6);
      expect(links.at(0).attributes('href')).toBe('/user1');
    });

    it('shows how many members are not shown', () => {
      expect(findMore().text()).toBe('+3 more');
    });

    it('links to the direct members list', () => {
      expect(findMembersLink().attributes('href')).toBe(
        '/groups/infra/transport/-/group_members?with_inherited_permissions=exclude',
      );
    });
  });

  describe('when all members fit in the avatars', () => {
    beforeEach(async () => {
      await createWithMembers(buildMembers(1));
    });

    it('shows the count without a "more" count', () => {
      expect(findMembersLink().text()).toBe('View 1 direct member');
      expect(findMore().exists()).toBe(false);
    });
  });

  describe('when the group has no direct members', () => {
    beforeEach(async () => {
      await createWithMembers(buildMembers(0));
    });

    it('shows no count and no avatars', () => {
      expect(findMembersLink().text()).toBe('View direct members');
      expect(findMembers().exists()).toBe(false);
    });
  });

  it('formats large counts for the locale', async () => {
    await createWithMembers(buildMembers(6, { count: 1000 }));

    expect(findMembersLink().text()).toBe('View 1,000 direct members');
    expect(findMore().text()).toBe('+994 more');
  });

  describe('when the API returns the count limit + 1', () => {
    beforeEach(async () => {
      await createWithMembers(buildMembers(6, { count: 1001 }));
    });

    it('shows the limit with a plus sign', () => {
      expect(findMembersLink().text()).toBe('View 1,000+ direct members');
    });

    it('does not show a "more" count', () => {
      expect(findMembers().findAll('a')).toHaveLength(6);
      expect(findMore().exists()).toBe(false);
    });
  });

  it('shows no avatar for a pending invite, and does not count it', async () => {
    await createWithMembers(buildMembers(2, { invites: 1 }));

    expect(findMembers().findAll('a')).toHaveLength(2);
    expect(findMembersLink().text()).toBe('View 2 direct members');
    expect(findMore().exists()).toBe(false);
  });

  it('shows no avatar for a minimal access member, and does not count it', async () => {
    await createWithMembers(buildMembers(5, { minimalAccess: 1, count: 8 }));

    expect(findMembers().findAll('a')).toHaveLength(5);
    expect(findMore().text()).toBe('+3 more');
  });

  describe('mentions disabled notice', () => {
    const findNotice = () => wrapper.findByTestId('group-popover-mentions-disabled');

    describe('when mentions are disabled', () => {
      beforeEach(async () => {
        await createWithMembers(buildMembers(2), { mentionsDisabled: true });
      });

      it('says that a mention notifies nobody, and still shows the members', () => {
        expect(findNotice().text()).toBe(
          'Mentions are disabled for this group. Mentioning it does not notify its members.',
        );
        expect(findMembersLink().text()).toBe('View 2 direct members');
      });
    });

    describe('when mentions are enabled', () => {
      beforeEach(async () => {
        await createWithMembers(buildMembers(2));
      });

      it('is not shown', () => {
        expect(findNotice().exists()).toBe(false);
      });
    });
  });

  describe('when the user can read the group but not its members', () => {
    beforeEach(async () => {
      createComponent(jest.fn().mockResolvedValue(noMembersAccessResponse));
      await waitForPromises();
    });

    it('shows only the group', () => {
      expect(findHeader().props()).toMatchObject({
        label: 'Infra / Transport',
        subLabel: '@infra/transport',
      });
      expect(findMembersLink().exists()).toBe(false);
    });

    it('does not report the expected error', () => {
      expect(Sentry.captureException).not.toHaveBeenCalled();
    });
  });

  describe.each`
    case                   | handler
    ${'is not found'}      | ${() => jest.fn().mockResolvedValue({ data: { groups: { nodes: [], __typename: 'GroupConnection' } } })}
    ${'cannot be fetched'} | ${() => jest.fn().mockRejectedValue(new Error('Network error'))}
  `('when the group $case', ({ handler }) => {
    beforeEach(async () => {
      createComponent(handler());
      await waitForPromises();
    });

    it('falls back to the group name prop', () => {
      expect(findHeader().props('label')).toBe('Transport');
      expect(findMembersLink().exists()).toBe(false);
    });
  });

  it('reports a request that fails', async () => {
    createComponent(jest.fn().mockRejectedValue(new Error('Network error')));
    await waitForPromises();

    expect(Sentry.captureException).toHaveBeenCalled();
  });
});
