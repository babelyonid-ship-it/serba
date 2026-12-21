import { SCAN_EXECUTION_DEFAULT } from '../mocks/mocks';

export const mockDastActionScanExecutionManifest = `scan_execution_policy:
  - name: ''
    description: ''
    enabled: true
${SCAN_EXECUTION_DEFAULT.rules}
    actions:
      - scan: dast
        site_profile: ''
        scanner_profile: ''
        scan_settings:
          ignore_default_before_after_script: true
${SCAN_EXECUTION_DEFAULT.skip}
`;
