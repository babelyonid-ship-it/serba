import { cloneDeep } from 'lodash-es';
import * as getters from 'ee/approvals/stores/modules/approval_settings/getters';

describe('Group settings store getters', () => {
  let settings;
  const initialSettings = {
    preventAuthorApproval: { value: true },
    preventCommittersApproval: { value: true },
    preventMrApprovalRuleEdit: { value: true },
    requireUserPassword: { value: true },
    requireSamlAuth: { value: true },
    removeApprovalsOnPush: { value: false },
    selectiveCodeOwnerRemovals: { value: false },
  };

  beforeEach(() => {
    settings = cloneDeep(initialSettings);
  });

  describe('settingChanged', () => {
    describe('when a setting is changed', () => {
      beforeEach(() => {
        settings.preventAuthorApproval.value = false;
      });

      it('returns true', () => {
        expect(getters.settingChanged({ settings, initialSettings })).toBe(true);
      });
    });

    describe('when the setting remains unchanged', () => {
      it('returns false', () => {
        expect(getters.settingChanged({ settings, initialSettings })).toBe(false);
      });
    });
  });
});
