import { scopeInputsSignature } from '~/oauth_application/utils';

describe('OAuth application utils', () => {
  describe('scopeInputsSignature', () => {
    const scope = {
      access: 'SELECTED_MEMBERSHIPS',
      permissions: ['read_project', 'read_member_role'],
      resourceIds: ['gid://gitlab/Project/3', 'gid://gitlab/Group/2'],
    };

    it('ignores the order of permissions and resources', () => {
      expect(scopeInputsSignature([scope])).toBe(
        scopeInputsSignature([
          {
            ...scope,
            permissions: ['read_member_role', 'read_project'],
            resourceIds: ['gid://gitlab/Group/2', 'gid://gitlab/Project/3'],
          },
        ]),
      );
    });

    it('differs for different permissions', () => {
      expect(scopeInputsSignature([scope])).not.toBe(
        scopeInputsSignature([{ ...scope, permissions: ['read_project'] }]),
      );
    });

    it('differs for different resources', () => {
      expect(scopeInputsSignature([scope])).not.toBe(
        scopeInputsSignature([{ ...scope, resourceIds: ['gid://gitlab/Project/3'] }]),
      );
    });

    it('handles a scope without resources', () => {
      expect(scopeInputsSignature([{ access: 'USER', permissions: ['read_user'] }])).toBe(
        '[{"access":"USER","permissions":["read_user"]}]',
      );
    });

    it('does not reorder the caller scopes', () => {
      const permissions = ['read_project', 'read_member_role'];

      scopeInputsSignature([{ ...scope, permissions }]);

      expect(permissions).toEqual(['read_project', 'read_member_role']);
    });
  });
});
