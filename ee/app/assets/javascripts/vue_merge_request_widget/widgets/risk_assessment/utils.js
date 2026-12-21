import { formatNumber, n__, s__, sprintf } from '~/locale';
import { EXTENSION_ICONS } from '~/vue_merge_request_widget/constants';
import {
  SEVERITY_LABELS,
  SEVERITY_LOW,
  SEVERITY_ORDER,
} from 'ee/vue_shared/components/severity_meter/constants';
import {
  AREA_STATUS_ASSESSED,
  AREA_STATUS_SKIPPED,
  HEADLINES,
  NEXT_STEPS,
  PARTIAL_HEADLINES,
  STATUS_COMPLETED,
  STATUS_FAILED,
  STATUS_RUNNING,
} from './constants';

export const getAssessedAreas = (areas) =>
  (areas ?? [])
    .filter((area) => area.status === AREA_STATUS_ASSESSED)
    .sort((a, b) => SEVERITY_ORDER.indexOf(b.riskLevel) - SEVERITY_ORDER.indexOf(a.riskLevel));

export const getSkippedAreas = (areas) =>
  (areas ?? []).filter((area) => area.status === AREA_STATUS_SKIPPED);

export const formatFilesCount = (count) =>
  sprintf(n__('RiskAssessment|%{count} file', 'RiskAssessment|%{count} files', count), {
    count: formatNumber(count),
  });

export const getUnassessedFilesCount = ({ changedFilesCount, assessedFilesCount }) =>
  changedFilesCount == null || assessedFilesCount == null
    ? 0
    : changedFilesCount - assessedFilesCount;

const unassessedStep = (count, hasSkippedAreas) => {
  const message = hasSkippedAreas
    ? n__(
        'RiskAssessment|Review the %{count} file that no valid risk area matches.',
        'RiskAssessment|Review the %{count} files that no valid risk area matches.',
        count,
      )
    : n__(
        'RiskAssessment|Review the %{count} file that no risk area matches.',
        'RiskAssessment|Review the %{count} files that no risk area matches.',
        count,
      );

  return sprintf(message, { count: formatNumber(count) });
};

export const getRiskAssessmentSummary = (riskAssessment) => {
  const { status, riskLevel, changedFilesCount, assessedFilesCount, areaResults, headSha, stale } =
    riskAssessment ?? {};

  const isRunning = status === STATUS_RUNNING;
  const isFailed = status === STATUS_FAILED;
  const hasResult = status === STATUS_COMPLETED && Boolean(riskLevel);
  const hasNoMatch = status === STATUS_COMPLETED && !riskLevel;

  const skippedAreasCount = getSkippedAreas(areaResults).length;
  const hasSkippedAreas = skippedAreasCount > 0;
  const hasFileCounts = changedFilesCount != null && assessedFilesCount != null;
  const unassessedFilesCount = getUnassessedFilesCount({ changedFilesCount, assessedFilesCount });
  const isPartial = hasResult && unassessedFilesCount > 0;
  const hasDetails = areaResults?.length > 0 || unassessedFilesCount > 0 || Boolean(headSha);
  const isStale = hasResult && Boolean(stale);

  let summaryTitle = (isPartial ? PARTIAL_HEADLINES : HEADLINES)[riskLevel];
  let summaryDetail = '';
  let nextSteps = [];

  if (isRunning) {
    summaryTitle = s__('RiskAssessment|%{boldStart}Risk assessment:%{boldEnd} Assessing...');
    summaryDetail = s__('RiskAssessment|GitLab Duo is assessing the latest commits.');
  } else if (isFailed) {
    summaryTitle = s__('RiskAssessment|%{boldStart}Risk assessment:%{boldEnd} Unavailable');
    summaryDetail = s__("RiskAssessment|The assessment didn't finish.");
    nextSteps = [s__('RiskAssessment|Review the changes.')];
  } else if (hasNoMatch) {
    summaryTitle = s__('RiskAssessment|%{boldStart}Risk assessment:%{boldEnd} Not assessed');
    summaryDetail = hasSkippedAreas
      ? s__('RiskAssessment|Every risk area that matches this change was skipped.')
      : s__('RiskAssessment|No risk area matches this change.');
    nextSteps = [
      hasSkippedAreas
        ? s__('RiskAssessment|Fix the skipped areas, or review the changes yourself.')
        : s__('RiskAssessment|Review the changes yourself, or add a risk area for these paths.'),
    ];
  } else if (hasResult) {
    // Reviewers over-trust a Low with unassessed files, or one from before the latest changes,
    // so it drops the "standard review" step.
    const isUnsureLow = riskLevel === SEVERITY_LOW && (isPartial || isStale);
    nextSteps = [
      !isUnsureLow && NEXT_STEPS[riskLevel],
      isPartial && unassessedStep(unassessedFilesCount, hasSkippedAreas),
      isStale && s__('RiskAssessment|Review the changes pushed since this assessment.'),
    ].filter(Boolean);
  }

  let statusIconName = EXTENSION_ICONS.neutral;
  if (isFailed) statusIconName = EXTENSION_ICONS.failed;
  if (hasResult) statusIconName = EXTENSION_ICONS.success;

  let meterLabel = s__('RiskAssessment|Risk level not available');
  if (isRunning) meterLabel = s__('RiskAssessment|Assessing risk');
  if (hasResult) {
    meterLabel = sprintf(s__('RiskAssessment|Risk level: %{level}'), {
      level: SEVERITY_LABELS[riskLevel],
    });
  }

  return {
    isRunning,
    isFailed,
    isPartial,
    isStale,
    isCollapsible: (hasResult || hasNoMatch) && hasDetails,
    unassessedFilesCount,
    skippedAreasCount,
    statusIconName,
    meterSeverity: hasResult ? riskLevel : null,
    meterLabel,
    summaryTitle:
      summaryTitle ?? s__('RiskAssessment|%{boldStart}Risk assessment:%{boldEnd} Not available'),
    summaryDetail,
    coverageText:
      // The line reads as a count of the current changes, which a stale result did not see.
      hasResult && hasFileCounts && !isStale
        ? sprintf(
            n__(
              'RiskAssessment|%{assessed} of %{total} file assessed',
              'RiskAssessment|%{assessed} of %{total} files assessed',
              changedFilesCount,
            ),
            {
              assessed: formatNumber(assessedFilesCount),
              total: formatNumber(changedFilesCount),
            },
          )
        : '',
    nextSteps,
  };
};
