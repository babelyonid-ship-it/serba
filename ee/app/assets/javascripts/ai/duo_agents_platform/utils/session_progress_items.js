import { s__ } from '~/locale';
import { AGENT_PLATFORM_STATUS_FAILED } from '../constants';
import { isSessionWithinRetention } from '.';

export const getSessionProgressItems = ({
  createdAt,
  updatedAt,
  status,
  hasLogs,
  showCreatedSession,
}) => {
  if (!isSessionWithinRetention(updatedAt)) return [];

  const items = [];
  const isCreating = !hasLogs && !status;

  if (isCreating || showCreatedSession) {
    items.push({
      id: isCreating ? 'creating-session' : 'created-session',
      text: isCreating
        ? s__('DuoAgentPlatform|Creating session')
        : s__('DuoAgentPlatform|Created session'),
      content: isCreating ? s__('DuoAgentPlatform|Takes a few seconds...') : null,
      showUser: !isCreating,
      timestamp: createdAt,
    });
  }

  if (!hasLogs && status && status !== AGENT_PLATFORM_STATUS_FAILED) {
    items.push({
      id: 'starting-job',
      text: s__('DuoAgentPlatform|Starting job'),
      content: s__('DuoAgentPlatform|Takes a few minutes...'),
      timestamp: createdAt,
    });
  }

  return items;
};
