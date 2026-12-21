import { openAgentSessionInPanel } from 'ee/notes/utils/open_agent_session';
import { eventHub, SHOW_SESSION } from 'ee/ai/events/panel';
import { getChatPanelConfig } from 'ee/ai/utils/chat_panel_config';

jest.mock('ee/ai/utils/chat_panel_config');

describe('openAgentSessionInPanel', () => {
  const usableConfig = {
    shouldShowBlockedState: false,
    defaultProps: { isDuoDisabled: false, isDuoAgentPlatformEnabled: true },
  };
  let result;

  beforeEach(() => {
    jest.spyOn(eventHub, '$emit');
  });

  describe('when the page has a usable Duo panel', () => {
    beforeEach(() => {
      getChatPanelConfig.mockReturnValue(usableConfig);
      result = openAgentSessionInPanel(123);
    });

    it('returns true', () => {
      expect(result).toBe(true);
    });

    it('shows the session in the panel', () => {
      expect(eventHub.$emit).toHaveBeenCalledWith(SHOW_SESSION, { id: 123 });
    });
  });

  describe.each`
    description                                 | config
    ${'when the page has no Duo panel'}         | ${null}
    ${'when the Duo panel is blocked'}          | ${{ ...usableConfig, shouldShowBlockedState: true }}
    ${'when Duo Chat is disabled'}              | ${{ ...usableConfig, defaultProps: { ...usableConfig.defaultProps, isDuoDisabled: true } }}
    ${'when Duo Agent Platform is not enabled'} | ${{ ...usableConfig, defaultProps: { ...usableConfig.defaultProps, isDuoAgentPlatformEnabled: false } }}
  `('$description', ({ config }) => {
    beforeEach(() => {
      getChatPanelConfig.mockReturnValue(config);
      result = openAgentSessionInPanel(123);
    });

    it('returns false', () => {
      expect(result).toBe(false);
    });

    it('does not show a session', () => {
      expect(eventHub.$emit).not.toHaveBeenCalled();
    });
  });
});
