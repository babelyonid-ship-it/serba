import {
  addDefaultVariablesToManifest,
  addDefaultVariablesToPolicy,
  buildScannerAction,
  hasUniqueScans,
  hasOnlyAllowedScans,
  hasSimpleScans,
} from 'ee/security_orchestration/components/policy_editor/scan_execution/lib/actions';
import {
  REPORT_TYPE_BUSINESS_LOGIC,
  REPORT_TYPE_DAST,
  REPORT_TYPE_DEPENDENCY_SCANNING,
  REPORT_TYPE_SAST,
  REPORT_TYPE_SAST_IAC,
  REPORT_TYPE_SECRET_DETECTION,
  REPORT_TYPE_API_FUZZING,
} from '~/vue_shared/security_reports/constants';
import {
  mockCustomScanExecutionManifest,
  mockCustomScanExecutionWithDefaultVariablesManifest,
} from 'ee_jest/security_orchestration/mocks/mock_scan_execution_policy_data';

const actionId = 'action_0';
jest.mock('lodash-es', () => ({
  ...jest.requireActual('lodash-es'),
  uniqueId: jest.fn().mockReturnValue(actionId),
}));

describe('buildScannerAction', () => {
  describe('DAST', () => {
    it('returns a DAST scanner action with empty profiles', () => {
      expect(buildScannerAction({ scanner: REPORT_TYPE_DAST })).toEqual({
        scan: REPORT_TYPE_DAST,
        site_profile: '',
        scanner_profile: '',
        id: actionId,
      });
    });

    it('returns a DAST scanner action with filled profiles', () => {
      const siteProfile = 'test_site_profile';
      const scannerProfile = 'test_scanner_profile';

      expect(
        buildScannerAction({ scanner: REPORT_TYPE_DAST, siteProfile, scannerProfile }),
      ).toEqual({
        scan: REPORT_TYPE_DAST,
        site_profile: siteProfile,
        scanner_profile: scannerProfile,
        id: actionId,
      });
    });
  });

  describe('non-DAST', () => {
    it('returns a non-DAST scanner action', () => {
      const scanner = 'sast';
      expect(buildScannerAction({ scanner })).toEqual({
        scan: scanner,
        id: actionId,
      });
    });
  });

  describe('optimized scanning', () => {
    describe('when isOptimized is true', () => {
      it('adds template property', () => {
        expect(buildScannerAction({ scanner: 'sast', isOptimized: true })).toEqual({
          scan: 'sast',
          id: 'action_0',
          template: 'latest',
        });
      });

      it('uses v2 as the default template for dependency_scanning', () => {
        expect(
          buildScannerAction({ scanner: REPORT_TYPE_DEPENDENCY_SCANNING, isOptimized: true }),
        ).toEqual({
          scan: REPORT_TYPE_DEPENDENCY_SCANNING,
          id: 'action_0',
          template: 'v2',
        });
      });
    });
  });

  describe('secure defaults', () => {
    it('does not add scan_settings by default', () => {
      expect(buildScannerAction({ scanner: REPORT_TYPE_SAST })).toEqual({
        scan: REPORT_TYPE_SAST,
        id: actionId,
      });
    });

    describe.each([REPORT_TYPE_SAST, 'container_scanning'])(
      'when applySecureDefaults is true for %s',
      (scanner) => {
        it('adds only scan_settings', () => {
          expect(buildScannerAction({ scanner, applySecureDefaults: true })).toEqual({
            scan: scanner,
            id: actionId,
            scan_settings: { ignore_default_before_after_script: true },
          });
        });
      },
    );

    it('adds scan_settings for dast', () => {
      expect(buildScannerAction({ scanner: REPORT_TYPE_DAST, applySecureDefaults: true })).toEqual({
        scan: REPORT_TYPE_DAST,
        id: actionId,
        site_profile: '',
        scanner_profile: '',
        scan_settings: { ignore_default_before_after_script: true },
      });
    });

    it('keeps the default variables unchanged', () => {
      expect(
        buildScannerAction({
          scanner: REPORT_TYPE_SAST,
          applySecureDefaults: true,
          withDefaultVariables: true,
        }),
      ).toEqual({
        scan: REPORT_TYPE_SAST,
        id: actionId,
        scan_settings: { ignore_default_before_after_script: true },
        variables: { SECURE_ENABLE_LOCAL_CONFIGURATION: 'false' },
      });
    });
  });
});

describe('addDefaultVariablesToPolicy', () => {
  const buildPayload = (scan, variables = undefined) => {
    return variables ? { actions: [{ scan, variables }] } : { actions: [{ scan }] };
  };

  it.each`
    policy                                                                                                   | expected
    ${buildPayload(REPORT_TYPE_SAST)}                                                                        | ${buildPayload(REPORT_TYPE_SAST, { SECURE_ENABLE_LOCAL_CONFIGURATION: 'false' })}
    ${buildPayload(REPORT_TYPE_SAST_IAC)}                                                                    | ${buildPayload(REPORT_TYPE_SAST_IAC, { SECURE_ENABLE_LOCAL_CONFIGURATION: 'false' })}
    ${buildPayload(REPORT_TYPE_SECRET_DETECTION)}                                                            | ${buildPayload(REPORT_TYPE_SECRET_DETECTION, { SECURE_ENABLE_LOCAL_CONFIGURATION: 'false' })}
    ${buildPayload(REPORT_TYPE_DAST)}                                                                        | ${buildPayload(REPORT_TYPE_DAST)}
    ${buildPayload(REPORT_TYPE_DAST, { SECURE_ENABLE_LOCAL_CONFIGURATION: 'false' })}                        | ${buildPayload(REPORT_TYPE_DAST)}
    ${buildPayload(REPORT_TYPE_API_FUZZING)}                                                                 | ${buildPayload(REPORT_TYPE_API_FUZZING)}
    ${buildPayload(REPORT_TYPE_API_FUZZING, { SECURE_ENABLE_LOCAL_CONFIGURATION: 'false' })}                 | ${buildPayload(REPORT_TYPE_API_FUZZING)}
    ${buildPayload(REPORT_TYPE_API_FUZZING, { SECURE_ENABLE_LOCAL_CONFIGURATION: 'false', OTHER: 'value' })} | ${buildPayload(REPORT_TYPE_API_FUZZING, { OTHER: 'value' })}
    ${buildPayload(REPORT_TYPE_SAST, { SECURE_ENABLE_LOCAL_CONFIGURATION: 'true' })}                         | ${buildPayload(REPORT_TYPE_SAST, { SECURE_ENABLE_LOCAL_CONFIGURATION: 'true' })}
    ${buildPayload(REPORT_TYPE_SECRET_DETECTION, { SECURE_ENABLE_LOCAL_CONFIGURATION: undefined })}          | ${buildPayload(REPORT_TYPE_SECRET_DETECTION, { SECURE_ENABLE_LOCAL_CONFIGURATION: undefined })}
  `('adds default variable to a policy with specific scanners', ({ policy, expected }) => {
    expect(addDefaultVariablesToPolicy({ policy })).toEqual(expected);
  });
});

describe('addDefaultVariablesToManifest', () => {
  it('adds default variable to a policy manifest with specific scanners', () => {
    expect(
      addDefaultVariablesToManifest({
        manifest: mockCustomScanExecutionManifest,
      }),
    ).toBe(mockCustomScanExecutionWithDefaultVariablesManifest);
  });
});

describe('hasUniqueScans', () => {
  describe('when all actions have unique scan values', () => {
    const actions = [{ scan: 'sast_iac' }, { scan: 'sast' }, { scan: 'secret_detection' }];

    it('returns true', () => {
      expect(hasUniqueScans(actions)).toBe(true);
    });
  });

  describe('when actions contain duplicate scan values', () => {
    const actions = [
      { scan: 'secret_detection' },
      { scan: 'sast' },
      { scan: 'secret_detection' }, // Duplicate scan value
    ];

    it('returns false', () => {
      expect(hasUniqueScans(actions)).toBe(false);
    });
  });

  it('returns true for an empty actions array', () => {
    expect(hasUniqueScans([])).toBe(true);
  });

  it('handles actions with missing scan property', () => {
    const actions = [
      { scan: 'secret_detection' },
      { otherProp: 'value' }, // Missing scan property
      { scan: 'sast' },
    ];

    // This test assumes that actions with missing scan properties are considered unique
    // Adjust the expectation based on the actual intended behavior
    expect(hasUniqueScans(actions)).toBe(true);
  });
});

describe('hasOnlyAllowedScans', () => {
  describe('when no actions have DAST scan type', () => {
    const actions = [
      { scan: 'sast' },
      { scan: 'secret_detection' },
      { scan: 'container_scanning' },
    ];

    it('returns true', () => {
      expect(hasOnlyAllowedScans(actions)).toBe(true);
    });
  });

  describe('when at least one action has DAST scan type', () => {
    const actions = [{ scan: 'sast' }, { scan: REPORT_TYPE_DAST }, { scan: 'secret_detection' }];

    it('returns false', () => {
      expect(hasOnlyAllowedScans(actions)).toBe(false);
    });
  });

  it('returns false with at least one action of a business logic scan type', () => {
    const actions = [{ scan: 'sast' }, { scan: REPORT_TYPE_BUSINESS_LOGIC }];

    expect(hasOnlyAllowedScans(actions)).toBe(false);
  });

  it('returns true for an empty actions array', () => {
    expect(hasOnlyAllowedScans([])).toBe(true);
  });
});

describe('hasSimpleScans', () => {
  describe('when all actions have only template: latest besides id and scan', () => {
    const actions = [{ id: 1, scan: 'sast', template: 'latest' }];

    it('returns true', () => {
      expect(hasSimpleScans(actions)).toBe(true);
    });
  });

  describe('when dependency_scanning action uses the default template: v2', () => {
    const actions = [{ id: 1, scan: REPORT_TYPE_DEPENDENCY_SCANNING, template: 'v2' }];

    it('returns true', () => {
      expect(hasSimpleScans(actions)).toBe(true);
    });
  });

  describe('when dependency_scanning action uses template: latest', () => {
    const actions = [{ id: 1, scan: REPORT_TYPE_DEPENDENCY_SCANNING, template: 'latest' }];

    it('returns false', () => {
      expect(hasSimpleScans(actions)).toBe(false);
    });
  });

  describe('when any action has additional properties', () => {
    const actions = [{ id: 1, scan: REPORT_TYPE_DAST, template: 'latest', runners: ['value'] }];

    it('returns false', () => {
      expect(hasSimpleScans(actions)).toBe(false);
    });
  });

  describe('when any action has different template value', () => {
    const actions = [{ id: 1, scan: 'secret_detection', template: 'default' }];

    it('returns false', () => {
      expect(hasSimpleScans(actions)).toBe(false);
    });
  });

  describe('when any action is missing template property', () => {
    const actions = [{ id: 1, scan: 'sast' }];

    it('returns false', () => {
      expect(hasSimpleScans(actions)).toBe(false);
    });
  });

  it('returns true for an empty actions array', () => {
    expect(hasSimpleScans([])).toBe(true);
  });

  describe('when action includes scan_settings and variables alongside template', () => {
    const actions = [
      {
        id: 1,
        scan: 'sast',
        template: 'latest',
        scan_settings: { ignore_default_before_after_script: true },
        variables: { SECURE_ENABLE_LOCAL_CONFIGURATION: 'false' },
      },
    ];

    it('returns true', () => {
      expect(hasSimpleScans(actions)).toBe(true);
    });
  });
});
