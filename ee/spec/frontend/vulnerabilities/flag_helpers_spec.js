import {
  isManagedAiFlag,
  isManualFlag,
  isScannerFp,
  hasActiveAiFpDetection,
  isAiDetectedAsFalsePositive,
  isPendingFpDetection,
  isFailedFpDetection,
  isCompletedFpDetection,
  isSastVrApplicable,
  eligibleSastVrVulnerabilities,
  hasResolutionInProgress,
  isSastFpDetectionApplicable,
  eligibleSastFpVulnerabilities,
  isScaVrApplicable,
  fpConfidenceLabel,
  fpConfidenceTextClass,
} from 'ee/vulnerabilities/flag_helpers';
import { FLAG_STATUSES } from 'ee/vulnerabilities/constants';
import { SECURITY_REPORT_TYPE_ENUM_DEPENDENCY_SCANNING } from '~/vue_shared/security_reports/constants';

describe('Vulnerability flag helpers', () => {
  describe('isManagedAiFlag', () => {
    it.each`
      origin                                | expected
      ${'ai_sast_fp_detection'}             | ${true}
      ${'ai_secret_detection_fp_detection'} | ${true}
      ${'ai_something_else'}                | ${false}
      ${'ai_'}                              | ${false}
      ${'manual_user'}                      | ${false}
      ${'vet'}                              | ${false}
      ${''}                                 | ${false}
      ${undefined}                          | ${false}
    `('returns $expected for origin "$origin"', ({ origin, expected }) => {
      expect(isManagedAiFlag({ origin })).toBe(expected);
    });

    it('returns false for null/undefined flag', () => {
      expect(isManagedAiFlag(null)).toBe(false);
      expect(isManagedAiFlag(undefined)).toBe(false);
    });
  });

  describe('isManualFlag', () => {
    it.each`
      origin                    | expected
      ${'manual_user'}          | ${true}
      ${'manual_'}              | ${true}
      ${'ai_sast_fp_detection'} | ${false}
      ${'vet'}                  | ${false}
      ${''}                     | ${false}
      ${undefined}              | ${false}
    `('returns $expected for origin "$origin"', ({ origin, expected }) => {
      expect(isManualFlag({ origin })).toBe(expected);
    });

    it('returns false for null/undefined flag', () => {
      expect(isManualFlag(null)).toBe(false);
      expect(isManualFlag(undefined)).toBe(false);
    });
  });

  describe('isScannerFp', () => {
    it.each`
      origin                    | expected
      ${'vet'}                  | ${true}
      ${'gitleaks'}             | ${true}
      ${'gitlab-dast'}          | ${true}
      ${'ai_sast_fp_detection'} | ${false}
      ${'manual_user'}          | ${false}
    `('returns $expected for origin "$origin"', ({ origin, expected }) => {
      expect(isScannerFp({ origin })).toBe(expected);
    });

    describe('when there is no flag record', () => {
      it('returns true', () => {
        expect(isScannerFp(null)).toBe(true);
        expect(isScannerFp(undefined)).toBe(true);
      });
    });
  });

  describe('hasActiveAiFpDetection', () => {
    it.each`
      flag                                                                            | expected
      ${{ status: FLAG_STATUSES.IN_PROGRESS, origin: 'ai_sast_fp_detection' }}        | ${true}
      ${{ status: FLAG_STATUSES.DETECTED_AS_FP, origin: 'ai_sast_fp_detection' }}     | ${true}
      ${{ status: FLAG_STATUSES.DETECTED_AS_NOT_FP, origin: 'ai_sast_fp_detection' }} | ${true}
      ${{ status: FLAG_STATUSES.FAILED, origin: 'ai_sast_fp_detection' }}             | ${true}
      ${{ status: FLAG_STATUSES.NOT_STARTED, origin: 'ai_sast_fp_detection' }}        | ${true}
      ${{ status: FLAG_STATUSES.DISMISSED, origin: 'ai_sast_fp_detection' }}          | ${false}
      ${{ status: FLAG_STATUSES.DETECTED_AS_FP, origin: 'manual_user' }}              | ${false}
      ${{ status: FLAG_STATUSES.NOT_STARTED, origin: 'vet' }}                         | ${false}
      ${{ status: null, origin: 'ai_sast_fp_detection' }}                             | ${false}
      ${null}                                                                         | ${false}
      ${undefined}                                                                    | ${false}
    `('returns $expected for flag $flag', ({ flag, expected }) => {
      expect(hasActiveAiFpDetection(flag)).toBe(expected);
    });
  });

  describe('isAiDetectedAsFalsePositive', () => {
    it.each`
      flag                                                                            | expected
      ${{ status: FLAG_STATUSES.DETECTED_AS_FP, origin: 'ai_sast_fp_detection' }}     | ${true}
      ${{ status: FLAG_STATUSES.DETECTED_AS_FP, origin: 'manual_user' }}              | ${false}
      ${{ status: FLAG_STATUSES.DETECTED_AS_FP, origin: 'vet' }}                      | ${false}
      ${{ status: FLAG_STATUSES.DETECTED_AS_NOT_FP, origin: 'ai_sast_fp_detection' }} | ${false}
      ${{ status: FLAG_STATUSES.IN_PROGRESS, origin: 'ai_sast_fp_detection' }}        | ${false}
      ${null}                                                                         | ${false}
      ${undefined}                                                                    | ${false}
    `('returns $expected for flag $flag', ({ flag, expected }) => {
      expect(isAiDetectedAsFalsePositive(flag)).toBe(expected);
    });
  });

  describe('isPendingFpDetection', () => {
    it.each`
      status                          | expected
      ${FLAG_STATUSES.NOT_STARTED}    | ${true}
      ${FLAG_STATUSES.IN_PROGRESS}    | ${true}
      ${FLAG_STATUSES.DETECTED_AS_FP} | ${false}
      ${FLAG_STATUSES.FAILED}         | ${false}
      ${FLAG_STATUSES.DISMISSED}      | ${false}
      ${undefined}                    | ${false}
    `('returns $expected for status $status', ({ status, expected }) => {
      expect(isPendingFpDetection({ status })).toBe(expected);
    });

    it('returns false for null/undefined flag', () => {
      expect(isPendingFpDetection(null)).toBe(false);
      expect(isPendingFpDetection(undefined)).toBe(false);
    });
  });

  describe('isFailedFpDetection', () => {
    it('returns true only for FAILED status', () => {
      expect(isFailedFpDetection({ status: FLAG_STATUSES.FAILED })).toBe(true);
      expect(isFailedFpDetection({ status: FLAG_STATUSES.IN_PROGRESS })).toBe(false);
      expect(isFailedFpDetection(null)).toBe(false);
      expect(isFailedFpDetection(undefined)).toBe(false);
    });
  });

  describe('isSastVrApplicable', () => {
    const baseVulnerability = {
      aiResolutionAvailable: true,
      duoSastVrWorkflowEnabled: true,
      latestFlag: null,
    };
    const baseContext = { duoAgentPlatformAvailable: true };

    describe('when all conditions are met', () => {
      it('returns true', () => {
        expect(isSastVrApplicable({ vulnerability: baseVulnerability, ...baseContext })).toBe(true);
      });
    });

    describe.each`
      override                                                                                                       | expected
      ${{ context: { duoAgentPlatformAvailable: false } }}                                                           | ${false}
      ${{ vulnerability: { aiResolutionAvailable: false } }}                                                         | ${false}
      ${{ vulnerability: { duoSastVrWorkflowEnabled: false } }}                                                      | ${false}
      ${{ vulnerability: { latestFlag: { status: FLAG_STATUSES.DETECTED_AS_FP, origin: 'ai_sast_fp_detection' } } }} | ${false}
      ${{ vulnerability: { latestFlag: { status: FLAG_STATUSES.DETECTED_AS_FP, origin: 'manual_user' } } }}          | ${true}
    `('when $override', ({ override, expected }) => {
      it(`returns ${expected}`, () => {
        expect(
          isSastVrApplicable({
            vulnerability: { ...baseVulnerability, ...(override.vulnerability ?? {}) },
            ...baseContext,
            ...(override.context ?? {}),
          }),
        ).toBe(expected);
      });
    });

    describe('when vulnerability is null', () => {
      it('returns false', () => {
        expect(isSastVrApplicable({ vulnerability: null, ...baseContext })).toBe(false);
      });
    });
  });

  describe('eligibleSastVrVulnerabilities', () => {
    const eligible = {
      aiResolutionAvailable: true,
      duoSastVrWorkflowEnabled: true,
      latestFlag: null,
    };
    const ineligible = {
      aiResolutionAvailable: false,
      duoSastVrWorkflowEnabled: true,
      latestFlag: null,
    };
    const context = { duoAgentPlatformAvailable: true };

    it('returns only the vulnerabilities for which SAST VR applies', () => {
      expect(eligibleSastVrVulnerabilities([eligible, ineligible], context)).toEqual([eligible]);
    });

    describe('when none are eligible', () => {
      it('returns an empty array', () => {
        expect(eligibleSastVrVulnerabilities([ineligible], context)).toEqual([]);
      });
    });

    describe('when the context disables SAST VR', () => {
      it('returns an empty array', () => {
        expect(
          eligibleSastVrVulnerabilities([eligible], {
            ...context,
            duoAgentPlatformAvailable: false,
          }),
        ).toEqual([]);
      });
    });

    describe('with a resolution in progress', () => {
      const inProgress = {
        ...eligible,
        aiWorkflows: {
          nodes: [{ workflowName: 'RESOLVE_SAST_VULNERABILITY', workflow: { status: 'RUNNING' } }],
        },
      };

      describe('when preventDuplicateResolutions is enabled', () => {
        it('excludes the vulnerability', () => {
          expect(
            eligibleSastVrVulnerabilities([eligible, inProgress], {
              ...context,
              preventDuplicateResolutions: true,
            }),
          ).toEqual([eligible]);
        });
      });

      describe('when preventDuplicateResolutions is disabled', () => {
        it('keeps the vulnerability', () => {
          expect(eligibleSastVrVulnerabilities([inProgress], context)).toEqual([inProgress]);
        });
      });
    });
  });

  describe('hasResolutionInProgress', () => {
    const session = (status, workflowName = 'RESOLVE_SAST_VULNERABILITY') => ({
      aiWorkflows: {
        nodes: [{ workflowName, workflow: { status, createdAt: '2026-11-20T10:00:00Z' } }],
      },
    });
    const mergeRequest = (state, human) => ({ state, author: { human } });

    it.each`
      description                                         | vulnerability                                                     | expected
      ${'a running resolution session'}                   | ${session('RUNNING')}                                             | ${true}
      ${'a created resolution session'}                   | ${session('CREATED')}                                             | ${true}
      ${'a finished resolution session'}                  | ${session('FINISHED')}                                            | ${false}
      ${'a running session of another workflow'}          | ${session('RUNNING', 'SAST_FP_DETECTION')}                        | ${false}
      ${'an open merge request a person did not author'}  | ${{ latestNonClosedMergeRequest: mergeRequest('opened', false) }} | ${true}
      ${'an open merge request from the legacy field'}    | ${{ mergeRequest: mergeRequest('opened', false) }}                | ${true}
      ${'an open merge request a person authored'}        | ${{ latestNonClosedMergeRequest: mergeRequest('opened', true) }}  | ${false}
      ${'a merged merge request a person did not author'} | ${{ latestNonClosedMergeRequest: mergeRequest('merged', false) }} | ${false}
      ${'no sessions and no merge request'}               | ${{}}                                                             | ${false}
    `('returns $expected for $description', ({ vulnerability, expected }) => {
      expect(hasResolutionInProgress(vulnerability)).toBe(expected);
    });
  });

  describe('isSastFpDetectionApplicable', () => {
    const baseVulnerability = {
      reportType: 'SAST',
      severity: 'CRITICAL',
      latestFlag: null,
    };
    const baseContext = { duoAgentPlatformAvailable: true, duoSastFpDetectionEnabled: true };

    describe('when all conditions are met', () => {
      it('returns true', () => {
        expect(
          isSastFpDetectionApplicable({ vulnerability: baseVulnerability, ...baseContext }),
        ).toBe(true);
      });
    });

    describe.each`
      override                                                                                                       | expected
      ${{ context: { duoSastFpDetectionEnabled: false } }}                                                           | ${false}
      ${{ context: { duoAgentPlatformAvailable: false } }}                                                           | ${false}
      ${{ vulnerability: { reportType: 'DEPENDENCY_SCANNING' } }}                                                    | ${false}
      ${{ vulnerability: { severity: 'HIGH' } }}                                                                     | ${true}
      ${{ vulnerability: { severity: 'MEDIUM' } }}                                                                   | ${true}
      ${{ vulnerability: { severity: 'UNKNOWN' } }}                                                                  | ${true}
      ${{ vulnerability: { latestFlag: { status: FLAG_STATUSES.IN_PROGRESS, origin: 'ai_sast_fp_detection' } } }}    | ${false}
      ${{ vulnerability: { latestFlag: { status: FLAG_STATUSES.DETECTED_AS_FP, origin: 'ai_sast_fp_detection' } } }} | ${false}
      ${{ vulnerability: { latestFlag: { status: FLAG_STATUSES.DETECTED_AS_FP, origin: 'manual_user' } } }}          | ${true}
      ${{ vulnerability: { latestFlag: { status: FLAG_STATUSES.DISMISSED, origin: 'ai_sast_fp_detection' } } }}      | ${true}
    `('when $override', ({ override, expected }) => {
      it(`returns ${expected}`, () => {
        expect(
          isSastFpDetectionApplicable({
            vulnerability: { ...baseVulnerability, ...(override.vulnerability ?? {}) },
            ...baseContext,
            ...(override.context ?? {}),
          }),
        ).toBe(expected);
      });
    });

    describe('when vulnerability is null', () => {
      it('returns false', () => {
        expect(isSastFpDetectionApplicable({ vulnerability: null, ...baseContext })).toBe(false);
      });
    });

    // The bulk API takes severity from the caller, so the report must not filter it out.
    it.each(['CRITICAL', 'critical', 'HIGH', 'high', 'MEDIUM', 'LOW', 'INFO', 'UNKNOWN'])(
      'applies regardless of the %s severity',
      (severity) => {
        expect(
          isSastFpDetectionApplicable({
            vulnerability: { ...baseVulnerability, severity },
            ...baseContext,
          }),
        ).toBe(true);
      },
    );
  });

  describe('eligibleSastFpVulnerabilities', () => {
    const eligible = { reportType: 'SAST', severity: 'CRITICAL', latestFlag: null };
    const ineligible = {
      reportType: 'DEPENDENCY_SCANNING',
      severity: 'CRITICAL',
      latestFlag: null,
    };
    const context = { duoAgentPlatformAvailable: true, duoSastFpDetectionEnabled: true };

    it('returns only the vulnerabilities for which SAST FP detection applies', () => {
      expect(eligibleSastFpVulnerabilities([eligible, ineligible], context)).toEqual([eligible]);
    });

    it('keeps SAST vulnerabilities below high severity', () => {
      const lowSeverity = { reportType: 'SAST', severity: 'LOW', latestFlag: null };

      expect(eligibleSastFpVulnerabilities([lowSeverity], context)).toEqual([lowSeverity]);
    });

    describe('when none are eligible', () => {
      it('returns an empty array', () => {
        expect(eligibleSastFpVulnerabilities([ineligible], context)).toEqual([]);
      });
    });

    describe('when the project has FP detection disabled', () => {
      it('returns an empty array', () => {
        expect(
          eligibleSastFpVulnerabilities([eligible], {
            ...context,
            duoSastFpDetectionEnabled: false,
          }),
        ).toEqual([]);
      });
    });
  });

  describe('isScaVrApplicable', () => {
    it.each`
      reportType                                       | expected
      ${SECURITY_REPORT_TYPE_ENUM_DEPENDENCY_SCANNING} | ${true}
      ${'SAST'}                                        | ${false}
      ${undefined}                                     | ${false}
    `('returns $expected for reportType $reportType', ({ reportType, expected }) => {
      expect(isScaVrApplicable({ vulnerability: { reportType } })).toBe(expected);
    });

    describe('when vulnerability is null', () => {
      it('returns false', () => {
        expect(isScaVrApplicable({ vulnerability: null })).toBe(false);
      });
    });
  });

  describe('isCompletedFpDetection', () => {
    it.each`
      status                              | expected
      ${FLAG_STATUSES.DETECTED_AS_FP}     | ${true}
      ${FLAG_STATUSES.DETECTED_AS_NOT_FP} | ${true}
      ${FLAG_STATUSES.IN_PROGRESS}        | ${false}
      ${FLAG_STATUSES.FAILED}             | ${false}
      ${FLAG_STATUSES.DISMISSED}          | ${false}
      ${undefined}                        | ${false}
    `('returns $expected for status $status', ({ status, expected }) => {
      expect(isCompletedFpDetection({ status })).toBe(expected);
    });
  });

  describe('fpConfidenceLabel and fpConfidenceTextClass', () => {
    it.each`
      confidenceScore | label       | textClass
      ${0.9}          | ${'High'}   | ${'gl-text-success'}
      ${0.8}          | ${'High'}   | ${'gl-text-success'}
      ${0.7}          | ${'Medium'} | ${'gl-text-warning'}
      ${0.6}          | ${'Low'}    | ${'gl-text-danger'}
      ${0.12}         | ${'Low'}    | ${'gl-text-danger'}
      ${0.01}         | ${'Low'}    | ${'gl-text-danger'}
      ${0}            | ${'None'}   | ${'gl-text-subtle'}
    `('maps a $confidenceScore score to "$label"', ({ confidenceScore, label, textClass }) => {
      expect(fpConfidenceLabel({ confidenceScore })).toBe(label);
      expect(fpConfidenceTextClass({ confidenceScore })).toBe(textClass);
    });

    it('treats a missing score as "None"', () => {
      expect(fpConfidenceLabel(null)).toBe('None');
      expect(fpConfidenceTextClass(undefined)).toBe('gl-text-subtle');
    });
  });
});
