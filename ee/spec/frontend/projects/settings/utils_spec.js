import {
  getAccessLevels,
  getAccessLevelInputFromEdges,
  getAccessLevelsRolesAndEEText,
} from 'ee/projects/settings/utils';
import { accessLevelsMockResponse, accessLevelsMockResult } from './mock_data';

describe('EE Utils', () => {
  describe('getAccessLevels', () => {
    it('takes accessLevels response data and returns accessLevels object', () => {
      const mergeAccessLevels = getAccessLevels(accessLevelsMockResponse);
      expect(mergeAccessLevels).toEqual(accessLevelsMockResult);
    });
  });

  describe('getAccessLevelInputFromEdges', () => {
    let edges;

    describe('when given an empty array of edges', () => {
      beforeEach(() => {
        edges = [];
      });

      it('returns an empty array', () => {
        const result = getAccessLevelInputFromEdges(edges);

        expect(result).toEqual([]);
      });
    });

    describe('when the node has an accessLevel', () => {
      beforeEach(() => {
        edges = [{ node: { accessLevel: 30 } }];
      });

      it('returns an array with accessLevel', () => {
        const result = getAccessLevelInputFromEdges(edges);

        expect(result).toEqual([{ accessLevel: 30 }]);
      });
    });

    describe('when the node has a deploy key', () => {
      beforeEach(() => {
        edges = [{ node: { deployKey: { id: 14 } } }];
      });

      it('returns an array with deployKeyId', () => {
        const result = getAccessLevelInputFromEdges(edges);

        expect(result).toEqual([{ deployKeyId: 14 }]);
      });
    });

    describe('when the node has a group id', () => {
      beforeEach(() => {
        edges = [{ node: { group: { id: 1 } } }];
      });

      it('returns an array with groupId', () => {
        const result = getAccessLevelInputFromEdges(edges);

        expect(result).toEqual([{ groupId: 1 }]);
      });
    });

    describe('when the node has a user id', () => {
      beforeEach(() => {
        edges = [{ node: { user: { id: 2 } } }];
      });

      it('returns an array with userId', () => {
        const result = getAccessLevelInputFromEdges(edges);

        expect(result).toEqual([{ userId: 2 }]);
      });
    });

    describe('when the node has an accessLevel, a group and a user', () => {
      beforeEach(() => {
        edges = [
          {
            node: {
              accessLevel: 30,
              group: { id: 1 },
              user: { id: 2 },
            },
          },
        ];
      });

      it('returns an array with groupId, and userId', () => {
        const result = getAccessLevelInputFromEdges(edges);

        expect(result).toEqual([{ groupId: 1, userId: 2 }]);
      });
    });

    describe('when given multiple edges', () => {
      beforeEach(() => {
        edges = [
          { node: { accessLevel: 30, group: { id: 1 } } },
          { node: { user: { id: 2 } } },
          { node: { accessLevel: 40 } },
        ];
      });

      it('returns an array with multiple objects', () => {
        const result = getAccessLevelInputFromEdges(edges);

        expect(result).toEqual([{ groupId: 1 }, { userId: 2 }, { accessLevel: 40 }]);
      });
    });

    describe('when the node has a member role id', () => {
      beforeEach(() => {
        edges = [{ node: { memberRole: { id: 42 } } }];
      });

      it('returns an array with memberRoleId', () => {
        const result = getAccessLevelInputFromEdges(edges);

        expect(result).toEqual([{ memberRoleId: 42 }]);
      });
    });

    describe('when the node has both an accessLevel and a memberRole', () => {
      beforeEach(() => {
        edges = [{ node: { accessLevel: 30, memberRole: { id: 42 } } }];
      });

      it('omits accessLevel because memberRole is checked before accessLevel', () => {
        const result = getAccessLevelInputFromEdges(edges);

        expect(result).toEqual([{ memberRoleId: 42 }]);
      });
    });
  });

  describe('getAccessLevelsRolesAndEEText', () => {
    let params;

    describe('with no roles, groups, or users', () => {
      beforeEach(() => {
        params = { roles: [], groups: [], users: [] };
      });

      it('returns an empty array', () => {
        const result = getAccessLevelsRolesAndEEText(params);

        expect(result).toEqual([]);
      });
    });

    describe('when only roles are present', () => {
      beforeEach(() => {
        params = { roles: [40], groups: [], users: [] };
      });

      it('returns roles text', () => {
        const result = getAccessLevelsRolesAndEEText(params);

        expect(result).toEqual(['Maintainers']);
      });
    });

    describe('when only groups are present', () => {
      beforeEach(() => {
        params = { roles: [], groups: [{ id: '1' }], users: [] };
      });

      it('returns groups text', () => {
        const result = getAccessLevelsRolesAndEEText(params);

        expect(result).toEqual(['1 group']);
      });
    });

    it('returns multiple groups text', () => {
      const result = getAccessLevelsRolesAndEEText({
        roles: [],
        groups: [{ id: '1' }, { id: '2' }],
        users: [],
      });
      expect(result).toEqual(['2 groups']);
    });

    describe('when only users are present', () => {
      beforeEach(() => {
        params = { roles: [], groups: [], users: [{ id: '1' }] };
      });

      it('returns users text', () => {
        const result = getAccessLevelsRolesAndEEText(params);

        expect(result).toEqual(['1 user']);
      });
    });

    it('returns multiple users text', () => {
      const result = getAccessLevelsRolesAndEEText({
        roles: [],
        groups: [],
        users: [{ id: '1' }, { id: '2' }],
      });
      expect(result).toEqual(['2 users']);
    });

    it('returns combined text for roles, groups, and users', () => {
      const result = getAccessLevelsRolesAndEEText({
        roles: [40],
        groups: [{ id: '1' }],
        users: [{ id: '2' }],
      });
      expect(result).toEqual(['Maintainers', '1 group', '1 user']);
    });

    describe('when member roles are present', () => {
      beforeEach(() => {
        params = {
          roles: [],
          groups: [],
          users: [],
          memberRoles: [{ id: '1', name: 'Lead Developer' }],
        };
      });

      it('returns custom role names', () => {
        const result = getAccessLevelsRolesAndEEText(params);

        expect(result).toEqual(['Lead Developer']);
      });
    });

    it('returns combined text including custom role names', () => {
      const result = getAccessLevelsRolesAndEEText({
        roles: [40],
        groups: [{ id: '1' }],
        users: [{ id: '2' }],
        memberRoles: [{ id: '3', name: 'Lead Developer' }],
      });
      expect(result).toEqual(['Maintainers', 'Lead Developer', '1 group', '1 user']);
    });

    it('returns combined text for multiple of each type', () => {
      const result = getAccessLevelsRolesAndEEText({
        roles: [30, 40],
        groups: [{ id: '1' }, { id: '2' }],
        users: [{ id: '3' }, { id: '4' }],
      });
      expect(result).toEqual(['Developers and Maintainers, Maintainers', '2 groups', '2 users']);
    });
  });
});
