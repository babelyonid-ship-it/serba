import {
  DEFAULT_SCAN_RESULT_POLICY,
  createPolicyObject,
  validatePolicy,
  hasRequireApprovalAction,
  hasRules,
  hasSettings,
  hasEnabledProjectSettings,
  getSettingAlertConfig,
} from 'ee/security_orchestration/components/policy_editor/scan_result/lib';
import {
  mockDefaultBranchesScanResultManifest,
  mockDefaultBranchesScanResultObject,
  mockApprovalSettingsPermittedInvalidScanResultManifest,
  mockFallbackInvalidScanResultManifest,
  mockInvalidRulesScanResultManifest,
  mockInvalidApprovalSettingScanResultManifest,
  mockInvalidGroupApprovalSettingStructureScanResultManifest,
} from 'ee_jest/security_orchestration/mocks/mock_scan_result_policy_data';
import {
  invalidYaml,
  unsupportedManifest,
  unsupportedManifestObject,
} from 'ee_jest/security_orchestration/mocks/mock_data';
import { APPROVAL_POLICY_TYPE } from 'ee/security_orchestration/components/constants';
import { fromYaml } from 'ee/security_orchestration/components/utils';

jest.mock('lodash-es', () => ({
  ...jest.requireActual('lodash-es'),
  uniqueId: jest.fn((prefix) => `${prefix}0`),
}));

describe('createPolicyObject', () => {
  it.each`
    title                                                                           | input                                    | output
    ${'returns the policy object and no errors for a supported manifest'}           | ${mockDefaultBranchesScanResultManifest} | ${{ policy: mockDefaultBranchesScanResultObject, parsingError: {} }}
    ${'returns the error policy object and the error for an unsupported manifest'}  | ${unsupportedManifest}                   | ${{ policy: { ...unsupportedManifestObject, type: 'approval_policy' }, parsingError: {} }}
    ${'returns the error policy object and the error for an invalid strategy name'} | ${invalidYaml}                           | ${{ policy: {}, parsingError: { actions: true, fallback: true, rules: true, settings: true } }}
  `('$title', ({ input, output }) => {
    expect(createPolicyObject(input)).toStrictEqual(output);
  });
});

describe('validatePolicy', () => {
  const codeOwnerRemovalSettingManifest = `type: approval_policy
name: Remove Code Owner approvals
enabled: true
rules:
  - type: any_merge_request
    branch_type: protected
    commits: any
actions:
  - type: require_approval
    approvals_required: 1
approval_settings:
  remove_code_owner_approvals_with_new_commit: true
`;

  it.each`
    title                                                                                    | input                                                         | output
    ${'returns empty object when there are no errors'}                                       | ${DEFAULT_SCAN_RESULT_POLICY}                                 | ${{}}
    ${'returns empty object with `approval_settings` containing permitted invalid settings'} | ${mockApprovalSettingsPermittedInvalidScanResultManifest}     | ${{}}
    ${'returns error objects for invalid content'}                                           | ${invalidYaml}                                                | ${{ actions: true, fallback: true, rules: true, settings: true }}
    ${'returns error objects for an invalid fallback value'}                                 | ${mockFallbackInvalidScanResultManifest}                      | ${{ fallback: true }}
    ${'returns error objects for an empty policy'}                                           | ${''}                                                         | ${{ actions: true, fallback: true, rules: true, settings: true }}
    ${'returns error objects for invalid rules'}                                             | ${mockInvalidRulesScanResultManifest}                         | ${{ rules: true }}
    ${'returns error objects for invalid settings'}                                          | ${mockInvalidApprovalSettingScanResultManifest}               | ${{ settings: true }}
    ${'returns error objects for invalid setting structure'}                                 | ${mockInvalidGroupApprovalSettingStructureScanResultManifest} | ${{ settings: true }}
    ${'returns error objects for the Code Owner removal setting, unsupported in rule mode'}  | ${codeOwnerRemovalSettingManifest}                            | ${{ settings: true }}
  `('$title', ({ input, output }) => {
    expect(
      validatePolicy(
        fromYaml({
          manifest: input,
          type: APPROVAL_POLICY_TYPE,
          addIds: true,
        }),
      ),
    ).toStrictEqual(output);
  });
});

describe('hasRequireApprovalAction', () => {
  it.each`
    actions                                                         | expected
    ${undefined}                                                    | ${false}
    ${[]}                                                           | ${false}
    ${[{ type: 'send_bot_message' }]}                               | ${false}
    ${[{ type: 'require_approval' }]}                               | ${true}
    ${[{ type: 'send_bot_message' }, { type: 'require_approval' }]} | ${true}
  `('returns $expected for $actions', ({ actions, expected }) => {
    expect(hasRequireApprovalAction(actions)).toBe(expected);
  });
});

describe('hasRules', () => {
  it.each`
    rules                         | expected
    ${undefined}                  | ${false}
    ${[]}                         | ${false}
    ${[{ type: '' }]}             | ${false}
    ${[{ type: 'scan_finding' }]} | ${true}
  `('returns $expected for $rules', ({ rules, expected }) => {
    expect(hasRules(rules)).toBe(expected);
  });
});

describe('hasSettings', () => {
  it.each`
    settings                                                      | expected
    ${undefined}                                                  | ${false}
    ${{}}                                                         | ${false}
    ${{ prevent_approval_by_author: false }}                      | ${false}
    ${{ block_protected_branch_modification: { enabled: true } }} | ${false}
    ${{ prevent_approval_by_author: true }}                       | ${true}
    ${{ block_group_branch_modification: { enabled: true } }}     | ${true}
    ${{ block_group_branch_modification: { enabled: false } }}    | ${false}
    ${{ block_group_branch_modification: null }}                  | ${false}
    ${{ block_group_branch_modification: undefined }}             | ${false}
    ${{ block_group_branch_modification: {} }}                    | ${false}
  `('returns $expected for $settings', ({ settings, expected }) => {
    expect(hasSettings(settings)).toBe(expected);
  });
});

describe('hasEnabledProjectSettings', () => {
  it.each`
    settings                                      | expected
    ${undefined}                                  | ${false}
    ${{}}                                         | ${false}
    ${{ block_branch_modification: true }}        | ${false}
    ${{ prevent_approval_by_author: false }}      | ${false}
    ${{ prevent_approval_by_author: true }}       | ${true}
    ${{ remove_approvals_with_new_commit: true }} | ${true}
    ${{ prevent_editing_approval_rules: true }}   | ${true}
    ${{ prevent_editing_approval_rules: false }}  | ${false}
  `('returns $expected for $settings', ({ settings, expected }) => {
    expect(hasEnabledProjectSettings(settings)).toBe(expected);
  });
});

describe('getSettingAlertConfig', () => {
  describe('when there are non-action parsing errors', () => {
    it('returns show: false', () => {
      const policy = { rules: [], actions: [] };
      const parsingError = { rules: true };
      expect(getSettingAlertConfig(policy, parsingError)).toEqual({ show: false, config: null });
    });
  });

  describe('when only actions have parsing errors', () => {
    it('still shows alert', () => {
      const policy = { rules: [], actions: [] };
      const parsingError = { actions: true };
      const result = getSettingAlertConfig(policy, parsingError);
      expect(result.show).toBe(true);
    });
  });

  describe('when policy has rules and require_approval action', () => {
    it('returns show: false', () => {
      const policy = {
        rules: [{ type: 'scan_finding' }],
        actions: [{ type: 'require_approval' }],
      };
      expect(getSettingAlertConfig(policy, {})).toEqual({ show: false, config: null });
    });
  });

  describe('when there are no rules, no actions and no project settings', () => {
    let result;

    beforeEach(() => {
      const policy = { rules: [], actions: [] };
      result = getSettingAlertConfig(policy, {});
    });

    it('returns danger', () => {
      expect(result.show).toBe(true);
      expect(result.config.variant).toBe('danger');
    });
  });

  describe('when there are no rules and no actions but there are project settings', () => {
    let result;

    beforeEach(() => {
      const policy = {
        rules: [],
        actions: [],
        approval_settings: { prevent_approval_by_author: true },
      };
      result = getSettingAlertConfig(policy, {});
    });

    it('returns warning', () => {
      expect(result.show).toBe(true);
      expect(result.config.variant).toBe('warning');
    });
  });

  describe('when there are rules, no require_approval action and no settings', () => {
    let result;

    beforeEach(() => {
      const policy = {
        rules: [{ type: 'scan_finding' }],
        actions: [{ type: 'send_bot_message' }],
      };
      result = getSettingAlertConfig(policy, {});
    });

    it('returns danger', () => {
      expect(result.show).toBe(true);
      expect(result.config.variant).toBe('danger');
    });
  });

  describe('when there are rules and settings but no require_approval action', () => {
    let policy;

    beforeEach(() => {
      policy = {
        rules: [{ type: 'scan_finding' }],
        actions: [{ type: 'send_bot_message' }],
        approval_settings: { prevent_approval_by_author: true },
      };
    });

    it('returns warning', () => {
      const result = getSettingAlertConfig(policy, {});
      expect(result.show).toBe(true);
      expect(result.config.variant).toBe('warning');
    });

    describe('and the policy is not in warn mode', () => {
      let result;

      beforeEach(() => {
        result = getSettingAlertConfig({ ...policy, enforcement_type: 'enforce' }, {});
      });

      it('returns enforced description', () => {
        expect(result.show).toBe(true);
        expect(result.config.variant).toBe('warning');
        expect(result.config.description).toContain('no approvals are required');
      });
    });

    describe('and the policy is in warn mode', () => {
      let result;

      beforeEach(() => {
        result = getSettingAlertConfig({ ...policy, enforcement_type: 'warn' }, {});
      });

      it('returns warn mode description', () => {
        expect(result.show).toBe(true);
        expect(result.config.variant).toBe('warning');
        expect(result.config.description).toContain('warn mode');
      });
    });
  });

  describe('when called without parsingError parameter', () => {
    it('returns show: false', () => {
      const policy = {
        rules: [{ type: 'scan_finding' }],
        actions: [{ type: 'require_approval' }],
      };
      expect(getSettingAlertConfig(policy)).toEqual({ show: false, config: null });
    });
  });

  describe('when no rules but has require_approval action and no project settings', () => {
    it('returns danger', () => {
      const policy = {
        rules: [],
        actions: [{ type: 'require_approval' }],
      };
      const result = getSettingAlertConfig(policy, {});
      expect(result.show).toBe(true);
      expect(result.config.variant).toBe('danger');
      expect(result.config.title).toContain('no effect');
    });
  });

  describe('when no rules but has require_approval action and has project settings', () => {
    it('returns warning', () => {
      const policy = {
        rules: [],
        actions: [{ type: 'require_approval' }],
        approval_settings: { prevent_approval_by_author: true },
      };
      const result = getSettingAlertConfig(policy, {});
      expect(result.show).toBe(true);
      expect(result.config.variant).toBe('warning');
      expect(result.config.title).toContain('project approval settings');
    });
  });
});
