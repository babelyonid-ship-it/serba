const statusIcons = {
  created: 'status_created',
  waiting_for_resource: 'status-waiting',
  preparing: 'status_preparing',
  waiting_for_callback: 'status_pending',
  pending: 'status_pending',
  running: 'status_running',
  success: 'status_success',
  failed: 'status_failed',
  canceling: 'status_canceled',
  canceled: 'status_canceled',
  skipped: 'status_skipped',
  manual: 'status_manual',
  scheduled: 'status_scheduled',
};

export const getCiStatusIcon = (status) =>
  Object.hasOwn(statusIcons, status) ? statusIcons[status] : undefined;
