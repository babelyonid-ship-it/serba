import { MEMBERS_ACTION_LIMIT } from 'ee/ai/integrations/components/member_access/constants';
import { memberActionResolvers } from 'ee/ai/integrations/graphql/member_access/action_resolvers';
import { CLAUDE_MEMBERS_STORAGE_KEY } from 'ee/ai/integrations/graphql/member_access/resolvers';

const GROUP_PATH = 'my-group';
const OWN_ID = 'gid://gitlab/User/1';
const ADA = 'gid://gitlab/User/2';
const BOB = 'gid://gitlab/User/3';

describe('Claude member action resolvers', () => {
  const disable = (userIds, groupPath = GROUP_PATH) =>
    memberActionResolvers.Mutation.claudeMembersDisable(null, { groupPath, userIds });
  const enable = (userIds, groupPath = GROUP_PATH) =>
    memberActionResolvers.Mutation.claudeMembersEnable(null, { groupPath, userIds });
  const users = (...ids) => ids.map((id) => ({ __typename: 'UserCore', id }));
  const stored = () => JSON.parse(localStorage.getItem(CLAUDE_MEMBERS_STORAGE_KEY));
  const manyIds = (count) =>
    Array.from({ length: count }, (_, id) => `gid://gitlab/User/${id + 10}`);

  beforeEach(() => {
    window.gon = { current_user_id: 1 };
  });

  afterEach(() => {
    localStorage.clear();
  });

  describe('claudeMembersDisable', () => {
    it('returns the members it disabled and stores them for the group', () => {
      expect(disable([ADA, BOB])).toEqual({
        __typename: 'ClaudeMembersDisablePayload',
        users: users(ADA, BOB),
        errors: [],
      });
      expect(stored()).toEqual({ [GROUP_PATH]: { disabledIds: [ADA, BOB] } });
    });

    it('returns a member that is named twice once', () => {
      expect(disable([ADA, ADA]).users).toEqual(users(ADA));
      expect(stored()[GROUP_PATH].disabledIds).toEqual([ADA]);
    });

    it('accepts as many members as the limit', () => {
      expect(disable(manyIds(MEMBERS_ACTION_LIMIT)).users).toHaveLength(MEMBERS_ACTION_LIMIT);
    });

    it.each([
      ['more members than the limit', () => manyIds(MEMBERS_ACTION_LIMIT + 1), 'too_many'],
      ['the current user among them', () => [ADA, OWN_ID], 'own_access'],
    ])('refuses %s and stores nothing', (_, ids, error) => {
      expect(disable(ids())).toEqual({
        __typename: 'ClaudeMembersDisablePayload',
        users: null,
        errors: [error],
      });
      expect(localStorage.getItem(CLAUDE_MEMBERS_STORAGE_KEY)).toBeNull();
    });

    describe('with a member already disabled', () => {
      beforeEach(() => {
        disable([ADA]);
      });

      it('returns only the members it newly disabled', () => {
        expect(disable([ADA, BOB]).users).toEqual(users(BOB));
        expect(stored()[GROUP_PATH].disabledIds).toEqual([ADA, BOB]);
      });

      it('leaves another group untouched', () => {
        expect(disable([ADA], 'other-group').users).toEqual(users(ADA));
        expect(stored()).toEqual({
          [GROUP_PATH]: { disabledIds: [ADA] },
          'other-group': { disabledIds: [ADA] },
        });
      });
    });

    describe('with members stored for the group', () => {
      const members = [{ id: ADA, name: 'Ada Byron', username: 'ada' }];

      beforeEach(() => {
        localStorage.setItem(
          CLAUDE_MEMBERS_STORAGE_KEY,
          JSON.stringify({ [GROUP_PATH]: { members } }),
        );
      });

      it('keeps them', () => {
        disable([ADA]);

        expect(stored()).toEqual({ [GROUP_PATH]: { members, disabledIds: [ADA] } });
      });
    });

    describe.each([
      'not json',
      '[]',
      '7',
      '"x"',
      JSON.stringify({ [GROUP_PATH]: 'x' }),
      JSON.stringify({ [GROUP_PATH]: { disabledIds: 'x' } }),
    ])('with the stored value %s', (value) => {
      beforeEach(() => {
        localStorage.setItem(CLAUDE_MEMBERS_STORAGE_KEY, value);
      });

      it('starts from nobody disabled', () => {
        expect(disable([ADA]).users).toEqual(users(ADA));
        expect(stored()).toEqual({ [GROUP_PATH]: { disabledIds: [ADA] } });
      });
    });
  });

  describe('claudeMembersEnable', () => {
    beforeEach(() => {
      disable([ADA, BOB]);
    });

    it('returns only the members that were disabled and stores the rest', () => {
      expect(enable([ADA, 'gid://gitlab/User/9'])).toEqual({
        __typename: 'ClaudeMembersEnablePayload',
        users: users(ADA),
        errors: [],
      });
      expect(stored()[GROUP_PATH].disabledIds).toEqual([BOB]);
    });

    it('returns a member that is named twice once', () => {
      expect(enable([ADA, ADA]).users).toEqual(users(ADA));
    });

    it('returns nobody for another group', () => {
      expect(enable([ADA], 'other-group').users).toEqual([]);
      expect(stored()[GROUP_PATH].disabledIds).toEqual([ADA, BOB]);
    });

    it('accepts as many members as the limit', () => {
      expect(enable([ADA, ...manyIds(MEMBERS_ACTION_LIMIT - 1)]).users).toEqual(users(ADA));
    });

    it('refuses more members than the limit and changes nothing', () => {
      expect(enable([ADA, ...manyIds(MEMBERS_ACTION_LIMIT)])).toEqual({
        __typename: 'ClaudeMembersEnablePayload',
        users: null,
        errors: ['too_many'],
      });
      expect(stored()[GROUP_PATH].disabledIds).toEqual([ADA, BOB]);
    });
  });
});
