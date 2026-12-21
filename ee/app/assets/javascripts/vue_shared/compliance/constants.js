import { s__ } from '~/locale';

export const COMPLIANCE_STATUS_OPTIONS = [
  {
    value: 'detected',
    text: s__('ComplianceViolation|Detected'),
  },
  {
    value: 'dismissed',
    text: s__('ComplianceViolation|Dismissed'),
  },
  {
    value: 'in_review',
    text: s__('ComplianceViolation|In review'),
  },
  {
    value: 'resolved',
    text: s__('ComplianceViolation|Resolved'),
  },
];

// Badge variant for each violation status: open violations stand out, closed ones recede.
export const COMPLIANCE_STATUS_BADGE_VARIANTS = {
  detected: 'danger',
  in_review: 'warning',
  resolved: 'success',
  dismissed: 'neutral',
};
