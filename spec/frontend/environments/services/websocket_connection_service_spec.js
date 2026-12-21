import { WebSocketWatchManager } from '@gitlab/cluster-client';
import {
  getWatchManager,
  resetWatchManager,
} from '~/environments/services/websocket_connection_service';

jest.mock('@gitlab/cluster-client', () => ({
  WebSocketWatchManager: jest.fn(),
}));

describe('getWatchManager', () => {
  beforeEach(() => {
    resetWatchManager();
  });

  describe('when configuration is provided', () => {
    const mockConfig = { url: 'wss://example.com' };
    let watchManager;

    beforeEach(() => {
      watchManager = getWatchManager(mockConfig);
    });

    it('creates new WebSocketWatchManager instance', () => {
      expect(WebSocketWatchManager).toHaveBeenCalledWith(mockConfig);
      expect(watchManager).toBeDefined();
    });
  });

  describe('when called multiple times', () => {
    const mockConfig = { url: 'wss://example.com' };
    let firstInstance;
    let secondInstance;

    beforeEach(() => {
      firstInstance = getWatchManager(mockConfig);
      secondInstance = getWatchManager();
    });

    it('returns existing instance', () => {
      expect(WebSocketWatchManager).toHaveBeenCalledTimes(1);
      expect(firstInstance).toBe(secondInstance);
    });
  });

  describe('when called without configuration and no existing instance', () => {
    it('throws error', () => {
      expect(() => {
        getWatchManager();
      }).toThrow('WebSocketWatchManager not initialized. Provide configuration first.');
    });
  });
});
