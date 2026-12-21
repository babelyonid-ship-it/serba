import { s__ } from '~/locale';

export const MEMBER_ACCESS_ENABLED = 'ENABLED';
export const MEMBER_ACCESS_DISABLED = 'DISABLED';

export const MEMBER_ACCESS_LABELS = {
  [MEMBER_ACCESS_ENABLED]: s__('AiGovernance|Enabled'),
  [MEMBER_ACCESS_DISABLED]: s__('AiGovernance|Disabled'),
};

export const MEMBER_CONNECTION_CONNECTED = 'CONNECTED';
export const MEMBER_CONNECTION_NOT_CONNECTED = 'NOT_CONNECTED';
export const MEMBER_CONNECTION_UNKNOWN = 'UNKNOWN';

export const MEMBER_CONNECTION_LABELS = {
  [MEMBER_CONNECTION_CONNECTED]: s__('AiGovernance|Connected'),
  [MEMBER_CONNECTION_NOT_CONNECTED]: s__('AiGovernance|Not connected'),
  [MEMBER_CONNECTION_UNKNOWN]: s__('AiGovernance|Unknown'),
};

// Unknown means GitLab cannot tell, so it is shown on a row but not offered as a filter.
export const MEMBER_CONNECTION_FILTERS = [
  MEMBER_CONNECTION_CONNECTED,
  MEMBER_CONNECTION_NOT_CONNECTED,
];

export const MEMBER_SORT_NAME_ASC = 'USER_FULL_NAME_ASC';
export const MEMBER_SORT_NAME_DESC = 'USER_FULL_NAME_DESC';

export const MEMBERS_PAGE_SIZE = 20;

// One enable or disable action changes at most this many members.
export const MEMBERS_ACTION_LIMIT = 100;
