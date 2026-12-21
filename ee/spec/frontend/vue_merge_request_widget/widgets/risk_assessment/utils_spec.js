import {
  getAssessedAreas,
  getRiskAssessmentSummary,
  getSkippedAreas,
} from 'ee/vue_merge_request_widget/widgets/risk_assessment/utils';
import { makeArea, makeRiskAssessment } from './mock_data';

describe('getAssessedAreas and getSkippedAreas', () => {
  it('sorts the assessed areas from the highest level down and sets skipped areas apart', () => {
    const areas = [
      makeArea({ name: 'low', riskLevel: 'LOW' }),
      makeArea({ name: 'bad', status: 'SKIPPED', riskLevel: null }),
      makeArea({ name: 'crit', riskLevel: 'CRITICAL' }),
    ];

    expect(getAssessedAreas(areas).map(({ name }) => name)).toEqual(['crit', 'low']);
    expect(getSkippedAreas(areas).map(({ name }) => name)).toEqual(['bad']);
  });

  it('returns no assessed areas on a backend without areaResults', () => {
    expect(getAssessedAreas(null)).toEqual([]);
  });
});

describe('getRiskAssessmentSummary', () => {
  const stateFor = (overrides) => getRiskAssessmentSummary(makeRiskAssessment(overrides));

  it('shows the level, coverage and next step of a full assessment', () => {
    expect(stateFor()).toMatchObject({
      isCollapsible: true,
      statusIconName: 'success',
      meterSeverity: 'HIGH',
      meterLabel: 'Risk level: High',
      summaryTitle: '%{boldStart}Risk assessment:%{boldEnd} High',
      summaryDetail: '',
      coverageText: '3 of 3 files assessed',
      nextSteps: ['Get a second reviewer for the High areas.'],
      unassessedFilesCount: 0,
    });
  });

  it('uses the singular for a change with one file', () => {
    expect(stateFor({ changedFilesCount: 1, assessedFilesCount: 1 }).coverageText).toBe(
      '1 of 1 file assessed',
    );
  });

  describe('with a partly assessed change', () => {
    it('says the level applies to the assessed files and adds a step for the rest', () => {
      expect(stateFor({ assessedFilesCount: 1 })).toMatchObject({
        unassessedFilesCount: 2,
        summaryTitle: '%{boldStart}Risk assessment:%{boldEnd} High for the assessed files',
        nextSteps: [
          'Get a second reviewer for the High areas.',
          'Review the 2 files that no risk area matches.',
        ],
      });
    });

    it('drops the standard review step for a Low, so the label is not over-trusted', () => {
      expect(stateFor({ riskLevel: 'LOW', assessedFilesCount: 2 }).nextSteps).toEqual([
        'Review the 1 file that no risk area matches.',
      ]);
    });

    describe('when some areas are skipped', () => {
      let state;

      beforeEach(() => {
        state = stateFor({
          assessedFilesCount: 2,
          areaResults: [makeArea(), makeArea({ name: 'bad', status: 'SKIPPED', riskLevel: null })],
        });
      });

      it('blames the skipped areas for the unassessed files', () => {
        expect(state.nextSteps).toContain('Review the 1 file that no valid risk area matches.');
      });
    });
  });

  it('reads as not assessed, with nothing to expand, on a backend without the new fields', () => {
    expect(
      stateFor({
        riskLevel: null,
        changedFilesCount: null,
        assessedFilesCount: null,
        areaResults: null,
        headSha: null,
      }),
    ).toMatchObject({ meterSeverity: null, coverageText: '', isCollapsible: false });
  });

  describe('when nothing else is listed', () => {
    let state;

    beforeEach(() => {
      state = stateFor({
        riskLevel: null,
        changedFilesCount: 0,
        assessedFilesCount: 0,
        areaResults: [],
      });
    });

    it('still expands to show the commit and criteria files', () => {
      expect(state.isCollapsible).toBe(true);
    });
  });

  it('treats an assessment without file counts as fully assessed, without coverage', () => {
    expect(stateFor({ assessedFilesCount: null })).toMatchObject({
      unassessedFilesCount: 0,
      coverageText: '',
      summaryTitle: '%{boldStart}Risk assessment:%{boldEnd} High',
    });
  });

  it.each`
    areas                                                 | detail                                                     | step
    ${[]}                                                 | ${'No risk area matches this change.'}                     | ${'Review the changes yourself, or add a risk area for these paths.'}
    ${[makeArea({ status: 'SKIPPED', riskLevel: null })]} | ${'Every risk area that matches this change was skipped.'} | ${'Fix the skipped areas, or review the changes yourself.'}
  `(
    'reads a completed assessment with no level as not assessed: $detail',
    ({ areas, detail, step }) => {
      expect(
        stateFor({ riskLevel: null, assessedFilesCount: 0, areaResults: areas }),
      ).toMatchObject({
        isCollapsible: true,
        statusIconName: 'neutral',
        meterSeverity: null,
        coverageText: '',
        summaryTitle: '%{boldStart}Risk assessment:%{boldEnd} Not assessed',
        summaryDetail: detail,
        nextSteps: [step],
      });
    },
  );

  it.each`
    status       | title                                                    | detail                                           | icon         | meterLabel                    | nextSteps
    ${'RUNNING'} | ${'%{boldStart}Risk assessment:%{boldEnd} Assessing...'} | ${'GitLab Duo is assessing the latest commits.'} | ${'neutral'} | ${'Assessing risk'}           | ${[]}
    ${'FAILED'}  | ${'%{boldStart}Risk assessment:%{boldEnd} Unavailable'}  | ${"The assessment didn't finish."}               | ${'failed'}  | ${'Risk level not available'} | ${['Review the changes.']}
  `('shows no result while $status', ({ status, title, detail, icon, meterLabel, nextSteps }) => {
    expect(stateFor({ status, riskLevel: null })).toMatchObject({
      isCollapsible: false,
      statusIconName: icon,
      meterSeverity: null,
      meterLabel,
      coverageText: '',
      nextSteps,
      summaryTitle: title,
      summaryDetail: detail,
    });
  });

  it.each`
    riskLevel | nextSteps
    ${'LOW'}  | ${['Review the changes pushed since this assessment.']}
    ${'HIGH'} | ${['Get a second reviewer for the High areas.', 'Review the changes pushed since this assessment.']}
  `(
    'never calls a stale $riskLevel result safe, and hides its coverage',
    ({ riskLevel, nextSteps }) => {
      expect(stateFor({ riskLevel, stale: true })).toMatchObject({
        isStale: true,
        coverageText: '',
        nextSteps,
      });
    },
  );

  it('reads as not available without an assessment', () => {
    expect(getRiskAssessmentSummary(null)).toMatchObject({
      summaryTitle: '%{boldStart}Risk assessment:%{boldEnd} Not available',
      isCollapsible: false,
    });
  });
});
