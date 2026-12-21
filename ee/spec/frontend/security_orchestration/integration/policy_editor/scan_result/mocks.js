import { GROUP_TYPE } from 'ee/security_orchestration/constants';

export const GROUP = {
  avatarUrl: null,
  id: 1,
  fullName: 'Name 1',
  fullPath: 'path/to/name-1',
  type: GROUP_TYPE,
};

export const mockRoleApproversApprovalManifest = `approval_policy:
  - name: ''
    description: ''
    enabled: true
    enforcement_type: warn
    rules:
      - type: ''
    actions:
      - type: require_approval
        approvals_required: 2
        role_approvers:
          - developer
      - type: send_bot_message
        enabled: true
    approval_settings:
      block_branch_modification: true
      prevent_pushing_and_force_pushing: true
      prevent_approval_by_author: true
      prevent_approval_by_commit_author: true
      remove_approvals_with_new_commit: true
      prevent_editing_approval_rules: false
      require_password_to_approve: false
    fallback_behavior:
      fail: closed
`;

export const mockLicenseApprovalManifest = `approval_policy:
  - name: ''
    description: ''
    enabled: true
    enforcement_type: warn
    rules:
      - type: license_finding
        match_on_inclusion_license: true
        licenses:
          allowed: []
        license_states: []
        branch_type: protected
    actions:
      - type: require_approval
        approvals_required: 1
      - type: send_bot_message
        enabled: true
    approval_settings:
      block_branch_modification: true
      prevent_pushing_and_force_pushing: true
      prevent_approval_by_author: true
      prevent_approval_by_commit_author: true
      remove_approvals_with_new_commit: true
      prevent_editing_approval_rules: false
      require_password_to_approve: false
    fallback_behavior:
      fail: closed
`;

export const mockLicenseApprovalWithLicenseExceptionsManifest = `approval_policy:
  - name: ''
    description: ''
    enabled: true
    enforcement_type: warn
    rules:
      - type: license_finding
        match_on_inclusion_license: true
        licenses:
          allowed:
            - name: Apache License 1.0
              packages:
                excluding:
                  purls:
                    - path:to-purl@12.1.2
                    - path:to-purl@12.1.3
            - name: Japan Network Information Center License
              packages:
                excluding:
                  purls:
                    - path:to-purl@12.1.2
        license_states: []
        branch_type: protected
    actions:
      - type: require_approval
        approvals_required: 1
      - type: send_bot_message
        enabled: true
    approval_settings:
      block_branch_modification: true
      prevent_pushing_and_force_pushing: true
      prevent_approval_by_author: true
      prevent_approval_by_commit_author: true
      remove_approvals_with_new_commit: true
      prevent_editing_approval_rules: false
      require_password_to_approve: false
    fallback_behavior:
      fail: closed
`;
