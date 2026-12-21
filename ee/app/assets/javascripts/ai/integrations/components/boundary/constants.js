import { s__ } from '~/locale';
import { CLAUDE_BOUNDARY_ALLOW, CLAUDE_BOUNDARY_DENY } from '../../constants';

export const CLAUDE_BOUNDARY_PICKER_TITLES = {
  [CLAUDE_BOUNDARY_ALLOW]: s__('AiGovernance|Allowed groups and projects'),
  [CLAUDE_BOUNDARY_DENY]: s__('AiGovernance|Denied groups and projects'),
};

// A boundary holds at most this many groups and projects together.
export const CLAUDE_BOUNDARY_LIMIT = 100;
