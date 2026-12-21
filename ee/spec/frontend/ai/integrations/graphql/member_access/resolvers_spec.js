import {
  CLAUDE_MEMBERS_STORAGE_KEY,
  membersResolvers,
} from 'ee/ai/integrations/graphql/member_access/resolvers';

const GROUP_PATH = 'my-group';

const storedMember = (id, name, extra = {}) => ({
  id: `gid://gitlab/User/${id}`,
  name,
  username: name.toLowerCase().replace(' ', '.'),
  connection: 'CONNECTED',
  ...extra,
});

const MEMBERS = [
  storedMember(2, 'Carol Diaz'),
  storedMember(3, 'Ada Byron', { connection: 'NOT_CONNECTED' }),
  storedMember(4, 'Bob Stone', { username: 'adaptor', connection: 'UNKNOWN' }),
];

describe('Claude members resolver', () => {
  const resolve = (args = {}) =>
    membersResolvers.Query.claudeMembers(null, { fullPath: GROUP_PATH, ...args });
  const names = (args) => resolve(args).nodes.map(({ user }) => user.name);
  const store = (group) =>
    localStorage.setItem(CLAUDE_MEMBERS_STORAGE_KEY, JSON.stringify({ [GROUP_PATH]: group }));

  beforeEach(() => {
    window.gon = {
      current_user_id: 1,
      current_user_fullname: 'Olivia Owner',
      current_username: 'olivia',
      current_user_avatar_url: '/olivia.png',
    };
  });

  afterEach(() => {
    localStorage.clear();
  });

  describe.each([
    ['nothing', null],
    ['text that is not JSON', 'not json'],
    ['a list', '[]'],
    ['the JSON value null', 'null'],
    ['no entry for the group', JSON.stringify({ [GROUP_PATH]: null })],
    ['a group that is not an object', JSON.stringify({ [GROUP_PATH]: 'members' })],
    ['members that are not a list', JSON.stringify({ [GROUP_PATH]: { members: 'ada' } })],
    ['only members without a name', JSON.stringify({ [GROUP_PATH]: { members: [{ id: 'x' }] } })],
  ])('with %s stored', (_, value) => {
    beforeEach(() => {
      if (value !== null) localStorage.setItem(CLAUDE_MEMBERS_STORAGE_KEY, value);
    });

    it('returns the current user as the only member', () => {
      expect(resolve()).toEqual({
        __typename: 'AiConnectorUserConnection',
        nodes: [
          {
            __typename: 'AiConnectorUser',
            access: 'ENABLED',
            connection: 'NOT_CONNECTED',
            user: {
              __typename: 'UserCore',
              id: 'gid://gitlab/User/1',
              name: 'Olivia Owner',
              username: 'olivia',
              avatarUrl: '/olivia.png',
              webPath: '/olivia',
            },
          },
        ],
        pageInfo: {
          __typename: 'PageInfo',
          hasPreviousPage: false,
          hasNextPage: false,
          startCursor: '0',
          endCursor: '0',
        },
      });
    });
  });

  describe('with members stored for the group', () => {
    beforeEach(() => {
      store({ members: MEMBERS, disabledIds: ['gid://gitlab/User/3'] });
    });

    it('returns them by name', () => {
      expect(names()).toEqual(['Ada Byron', 'Bob Stone', 'Carol Diaz']);
    });

    it('returns them by name in reverse for the descending sort', () => {
      expect(names({ sort: 'USER_FULL_NAME_DESC' })).toEqual([
        'Carol Diaz',
        'Bob Stone',
        'Ada Byron',
      ]);
    });

    it('returns only the current user for another group', () => {
      expect(
        membersResolvers.Query.claudeMembers(null, { fullPath: 'other-group' }).nodes.map(
          ({ user }) => user.name,
        ),
      ).toEqual(['Olivia Owner']);
    });

    it('marks only the stored ids as disabled', () => {
      expect(resolve().nodes.map(({ access }) => access)).toEqual([
        'DISABLED',
        'ENABLED',
        'ENABLED',
      ]);
    });

    it('fills the profile path from the username', () => {
      expect(resolve().nodes[0].user.webPath).toBe('/ada.byron');
    });

    it.each([
      ['ADA', ['Ada Byron', 'Bob Stone']],
      [' carol ', ['Carol Diaz']],
      ['nobody', []],
      ['', ['Ada Byron', 'Bob Stone', 'Carol Diaz']],
    ])('matches the search %j against names and usernames', (search, expected) => {
      expect(names({ search })).toEqual(expected);
    });

    it.each([
      [{ access: 'DISABLED' }, ['Ada Byron']],
      [{ access: 'ENABLED' }, ['Bob Stone', 'Carol Diaz']],
      [{ connection: 'CONNECTED' }, ['Carol Diaz']],
      [{ connection: 'UNKNOWN' }, ['Bob Stone']],
      [{ access: 'ENABLED', connection: 'NOT_CONNECTED' }, []],
      [{ access: 'ENABLED', search: 'stone' }, ['Bob Stone']],
    ])('filters by %j', (args, expected) => {
      expect(names(args)).toEqual(expected);
    });

    it('returns no cursors for an empty result', () => {
      expect(resolve({ search: 'nobody' }).pageInfo).toMatchObject({
        hasPreviousPage: false,
        hasNextPage: false,
        startCursor: null,
        endCursor: null,
      });
    });
  });

  describe('with an entry that is not a member next to one that is', () => {
    beforeEach(() => {
      store({
        members: [
          null,
          'ada',
          storedMember(2, 'Carol Diaz', { webPath: '/users/carol', avatarUrl: '/carol.png' }),
        ],
      });
    });

    it('returns only the member, with the stored profile path and avatar', () => {
      expect(resolve().nodes.map(({ user }) => user)).toEqual([
        {
          __typename: 'UserCore',
          id: 'gid://gitlab/User/2',
          name: 'Carol Diaz',
          username: 'carol.diaz',
          avatarUrl: '/carol.png',
          webPath: '/users/carol',
        },
      ]);
    });
  });

  describe('with a member stored without an avatar', () => {
    beforeEach(() => {
      store({ members: [storedMember(2, 'Carol Diaz', { avatarUrl: 7 })] });
    });

    it('returns no avatar', () => {
      expect(resolve().nodes[0].user.avatarUrl).toBeNull();
    });
  });

  describe('with a connection that is not a known value', () => {
    beforeEach(() => {
      store({ members: [storedMember(2, 'Carol Diaz', { connection: 'MAYBE' })] });
    });

    it('returns the member as not connected', () => {
      expect(resolve().nodes[0].connection).toBe('NOT_CONNECTED');
    });
  });

  describe('with more members than a page', () => {
    beforeEach(() => {
      store({
        members: Array.from({ length: 5 }, (_, index) =>
          storedMember(index + 2, `Member ${index}`),
        ),
      });
    });

    it('returns the first page', () => {
      const { nodes, pageInfo } = resolve({ first: 2 });

      expect(nodes.map(({ user }) => user.name)).toEqual(['Member 0', 'Member 1']);
      expect(pageInfo).toMatchObject({
        hasPreviousPage: false,
        hasNextPage: true,
        startCursor: '0',
        endCursor: '1',
      });
    });

    it('returns the page after a cursor', () => {
      const { nodes, pageInfo } = resolve({ first: 2, after: '1' });

      expect(nodes.map(({ user }) => user.name)).toEqual(['Member 2', 'Member 3']);
      expect(pageInfo).toMatchObject({ hasPreviousPage: true, hasNextPage: true });
    });

    it('returns the last page', () => {
      const { nodes, pageInfo } = resolve({ first: 2, after: '3' });

      expect(nodes.map(({ user }) => user.name)).toEqual(['Member 4']);
      expect(pageInfo).toMatchObject({ hasPreviousPage: true, hasNextPage: false });
    });

    it('returns the page before a cursor', () => {
      const { nodes, pageInfo } = resolve({ last: 2, before: '4' });

      expect(nodes.map(({ user }) => user.name)).toEqual(['Member 2', 'Member 3']);
      expect(pageInfo).toMatchObject({
        hasPreviousPage: true,
        hasNextPage: true,
        startCursor: '2',
        endCursor: '3',
      });
    });

    it('returns a short first page before an early cursor', () => {
      expect(names({ last: 2, before: '1' })).toEqual(['Member 0']);
    });

    it('returns the last rows before a cursor past the end', () => {
      const { nodes, pageInfo } = resolve({ last: 2, before: '9' });

      expect(nodes.map(({ user }) => user.name)).toEqual(['Member 3', 'Member 4']);
      expect(pageInfo).toMatchObject({ hasNextPage: false, endCursor: '4' });
    });

    it('returns every row before a cursor with no page size', () => {
      expect(names({ last: null, before: '2' })).toEqual(['Member 0', 'Member 1']);
    });
  });
});
