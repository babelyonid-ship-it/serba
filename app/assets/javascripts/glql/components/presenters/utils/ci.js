import { getCiStatusIcon } from '~/ci/common/status_icons';
import { s__ } from '~/locale';

const statusText = {
  created: s__('CiStatusText|Created'),
  waiting_for_resource: s__('CiStatusText|Waiting'),
  preparing: s__('CiStatusText|Preparing'),
  waiting_for_callback: s__('CiStatusText|Waiting'),
  pending: s__('CiStatusText|Pending'),
  running: s__('CiStatusText|Running'),
  success: s__('CiStatusText|Passed'),
  failed: s__('CiStatusText|Failed'),
  canceling: s__('CiStatusText|Canceling'),
  canceled: s__('CiStatusText|Canceled'),
  skipped: s__('CiStatusText|Skipped'),
  manual: s__('CiStatusText|Manual'),
  scheduled: s__('CiStatusText|Scheduled'),
};

export const ciStatusToIcon = (status) => {
  if (status == null) return null;
  const normalized = String(status).toLowerCase();
  const icon = getCiStatusIcon(normalized);
  const text = statusText[normalized];
  return icon && text ? { icon, text } : null;
};
