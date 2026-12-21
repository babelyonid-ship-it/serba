import { NAMESPACE_TYPES } from 'ee/security_orchestration/constants';

export const DEFAULT_PROVIDE = {
  designatedAsCsp: false,
  disableSecurityPolicyProject: false,
  policyEditorEmptyStateSvgPath: 'path/to/svg',
  namespaceId: 1,
  namespacePath: 'path/to/project',
  namespaceType: NAMESPACE_TYPES.PROJECT,
  scanPolicyDocumentationPath: 'path/to/policy-docs',
  assignedPolicyProject: {},
  enabledExperiments: [],
  globalGroupApproversEnabled: false,
  policiesPath: 'path/to/policies',
  roleApproverTypes: [],
  rootNamespacePath: 'path/to/root',
  parsedSoftwareLicenses: [],
  timezones: [],
  existingPolicy: undefined,
  policyEditorEnabled: false,
};

export const SCAN_EXECUTION_DEFAULT = {
  rules: `    rules:
      - type: pipeline
        branch_type: default
      - type: pipeline
        branch_type: target_default
        pipeline_sources:
          including:
            - merge_request_event`,

  actions: `    actions:
      - scan: secret_detection
        template: latest
        scan_settings:
          ignore_default_before_after_script: true
        variables:
          SECURE_ENABLE_LOCAL_CONFIGURATION: 'false'`,

  skip: `    skip_ci:
      allowed: true`,
};
