import {
  PERMISSIONS_STATE,
  getPermissionsState,
} from 'ee/security_orchestration/policy_permissions';

describe('policy permissions', () => {
  describe('getPermissionsState', () => {
    it.each`
      permissions                                                     | failed   | expected
      ${null}                                                         | ${false} | ${PERMISSIONS_STATE.LOADING}
      ${null}                                                         | ${true}  | ${PERMISSIONS_STATE.FAILED}
      ${{}}                                                           | ${false} | ${PERMISSIONS_STATE.DENIED}
      ${{ createSecurityPolicy: false, modifySecurityPolicy: false }} | ${false} | ${PERMISSIONS_STATE.DENIED}
      ${{ createSecurityPolicy: true, modifySecurityPolicy: false }}  | ${false} | ${PERMISSIONS_STATE.ALLOWED}
      ${{ createSecurityPolicy: false, modifySecurityPolicy: true }}  | ${false} | ${PERMISSIONS_STATE.ALLOWED}
    `(
      'returns $expected for permissions $permissions and failed $failed',
      ({ permissions, failed, expected }) => {
        expect(getPermissionsState({ permissions, failed })).toBe(expected);
      },
    );

    it('lets a response that lands after a failure win', () => {
      const permissions = { createSecurityPolicy: false, modifySecurityPolicy: true };

      expect(getPermissionsState({ permissions, failed: true })).toBe(PERMISSIONS_STATE.ALLOWED);
    });
  });
});
