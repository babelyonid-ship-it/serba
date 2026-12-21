import { eventHub, SHOW_SESSION } from 'ee/ai/events/panel';
import { getChatPanelConfig } from 'ee/ai/utils/chat_panel_config';

/**
 * Opens the session in the Duo side panel when the page has a usable one.
 * Returns false when it does not, so the caller can let the link navigate.
 */
export const openAgentSessionInPanel = (id) => {
  const config = getChatPanelConfig();
  const canShowSession =
    config &&
    !config.shouldShowBlockedState &&
    !config.defaultProps.isDuoDisabled &&
    config.defaultProps.isDuoAgentPlatformEnabled;
  if (!canShowSession) return false;

  eventHub.$emit(SHOW_SESSION, { id });
  return true;
};
