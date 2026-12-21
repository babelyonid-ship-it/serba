import { createWebSocket, parseMessage, closeSocket } from '~/lib/utils/websocket_utils';

const TEST_URL = 'ws://test.com';
const INVALID_INPUTS = [
  ['null', null],
  ['undefined', undefined],
  ['object without required method', { someOtherMethod: jest.fn() }],
];
global.WebSocket = jest.fn();

global.WebSocket.CONNECTING = 0;
global.WebSocket.OPEN = 1;
global.WebSocket.CLOSING = 2;
global.WebSocket.CLOSED = 3;

const createAndConnectSocket = (url = TEST_URL, handlers = {}) => {
  const connection = createWebSocket(url, handlers);
  connection.connect();
  return connection;
};

describe('WebSocket Utils', () => {
  let mockWebSocket;

  beforeEach(() => {
    jest.clearAllMocks();

    mockWebSocket = {
      readyState: global.WebSocket.CONNECTING,
      send: jest.fn(),
      close: jest.fn(),
      onopen: null,
      onmessage: null,
      onclose: null,
      onerror: null,
    };

    global.WebSocket.mockImplementation(() => mockWebSocket);
  });

  describe('createWebSocket', () => {
    describe('initialization', () => {
      it('should create connection object with default handlers', () => {
        const connection = createWebSocket(TEST_URL);

        expect(connection).toHaveProperty('connect');
        expect(connection).toHaveProperty('send');
        expect(connection).toHaveProperty('isConnected');
        expect(connection).toHaveProperty('isConnecting');
        expect(connection).toHaveProperty('close');

        expect(typeof connection.connect).toBe('function');
        expect(typeof connection.send).toBe('function');
        expect(typeof connection.isConnected).toBe('function');
        expect(typeof connection.isConnecting).toBe('function');
        expect(typeof connection.close).toBe('function');
      });

      describe('when connect is called', () => {
        beforeEach(() => {
          createAndConnectSocket();
        });

        it('should create WebSocket instance', () => {
          expect(global.WebSocket).toHaveBeenCalledWith(TEST_URL);
          expect(global.WebSocket).toHaveBeenCalledTimes(1);
        });
      });
    });

    describe('event handlers', () => {
      describe('when custom open and message handlers are given', () => {
        const mockOnOpen = jest.fn();
        const mockOnMessage = jest.fn();

        beforeEach(() => {
          createAndConnectSocket(TEST_URL, {
            onOpen: mockOnOpen,
            onMessage: mockOnMessage,
          });
        });

        it('should call custom event handlers', () => {
          mockWebSocket.onopen({ type: 'open' });
          expect(mockOnOpen).toHaveBeenCalledTimes(1);
          expect(mockOnOpen).toHaveBeenCalledWith({ type: 'open' });

          const messageEvent = { type: 'message', data: 'test message' };
          mockWebSocket.onmessage(messageEvent);
          expect(mockOnMessage).toHaveBeenCalledTimes(1);
          expect(mockOnMessage).toHaveBeenCalledWith(messageEvent);
        });
      });

      describe('when custom error and close handlers are given', () => {
        const mockOnError = jest.fn();
        const mockOnClose = jest.fn();

        beforeEach(() => {
          createAndConnectSocket(TEST_URL, {
            onError: mockOnError,
            onClose: mockOnClose,
          });
        });

        it('should call onError and onClose handlers', () => {
          const errorEvent = { type: 'error', message: 'Connection failed' };
          mockWebSocket.onerror(errorEvent);
          expect(mockOnError).toHaveBeenCalledTimes(1);
          expect(mockOnError).toHaveBeenCalledWith(errorEvent);

          const closeEvent = { type: 'close', code: 1000 };
          mockWebSocket.onclose(closeEvent);
          expect(mockOnClose).toHaveBeenCalledTimes(1);
          expect(mockOnClose).toHaveBeenCalledWith(closeEvent);
        });
      });

      describe('when WebSocket constructor throws', () => {
        const mockOnError = jest.fn();
        const constructorError = new Error('WebSocket constructor failed');

        beforeEach(() => {
          global.WebSocket.mockImplementation(() => {
            throw constructorError;
          });
          createAndConnectSocket(TEST_URL, { onError: mockOnError });
        });

        it('should call onError handler', () => {
          expect(mockOnError).toHaveBeenCalledTimes(1);
          expect(mockOnError).toHaveBeenCalledWith(constructorError);
        });
      });
    });

    describe('connection state', () => {
      describe('isConnected', () => {
        describe.each([
          [global.WebSocket.CONNECTING, false],
          [global.WebSocket.OPEN, true],
          [global.WebSocket.CLOSING, false],
          [global.WebSocket.CLOSED, false],
        ])('when readyState is %s', (readyState, expected) => {
          let connection;

          beforeEach(() => {
            connection = createAndConnectSocket();

            mockWebSocket.readyState = readyState;
          });

          it(`should return ${expected}`, () => {
            expect(connection.isConnected()).toBe(expected);
          });
        });
      });

      describe('isConnecting', () => {
        describe.each([
          [global.WebSocket.CONNECTING, true],
          [global.WebSocket.OPEN, false],
          [global.WebSocket.CLOSING, false],
          [global.WebSocket.CLOSED, false],
        ])('when readyState is %s', (readyState, expected) => {
          let connection;

          beforeEach(() => {
            connection = createAndConnectSocket();

            mockWebSocket.readyState = readyState;
          });

          it(`should return ${expected}`, () => {
            expect(connection.isConnecting()).toBe(expected);
          });
        });
      });
    });

    describe('sending messages', () => {
      let connection;

      beforeEach(() => {
        connection = createAndConnectSocket();
      });

      describe('when connected', () => {
        beforeEach(() => {
          mockWebSocket.readyState = global.WebSocket.OPEN;
        });

        it('should send string message', () => {
          connection.send('test message');

          expect(mockWebSocket.send).toHaveBeenCalledTimes(1);
          expect(mockWebSocket.send).toHaveBeenCalledWith('test message');
        });

        it('should stringify object message', () => {
          const message = { type: 'test', data: 'value' };
          connection.send(message);

          expect(mockWebSocket.send).toHaveBeenCalledTimes(1);
          expect(mockWebSocket.send).toHaveBeenCalledWith(JSON.stringify(message));
        });
      });

      describe('when not connected', () => {
        beforeEach(() => {
          mockWebSocket.readyState = global.WebSocket.CONNECTING;
        });

        it('should not send message', () => {
          connection.send('test message');

          expect(mockWebSocket.send).not.toHaveBeenCalled();
        });
      });
    });

    describe('closing the socket', () => {
      let connection;

      beforeEach(() => {
        connection = createAndConnectSocket();
      });

      describe('when in OPEN state', () => {
        beforeEach(() => {
          mockWebSocket.readyState = global.WebSocket.OPEN;
          connection.close();
        });

        it('should close socket with code 1000', () => {
          expect(mockWebSocket.close).toHaveBeenCalledTimes(1);
          expect(mockWebSocket.close).toHaveBeenCalledWith(1000);
        });
      });

      describe('when in CONNECTING state', () => {
        beforeEach(() => {
          mockWebSocket.readyState = global.WebSocket.CONNECTING;
          connection.close();
        });

        it('should close socket with code 1000', () => {
          expect(mockWebSocket.close).toHaveBeenCalledTimes(1);
          expect(mockWebSocket.close).toHaveBeenCalledWith(1000);
        });
      });

      describe('when in CLOSED state', () => {
        beforeEach(() => {
          mockWebSocket.readyState = global.WebSocket.CLOSED;
          connection.close();
        });

        it('should not close socket', () => {
          expect(mockWebSocket.close).not.toHaveBeenCalled();
        });
      });
    });

    describe('parseMessage', () => {
      it('should parse JSON string message', async () => {
        const event = { data: '{"type": "test", "value": 123}' };
        const result = await parseMessage(event);

        expect(result).toEqual({ type: 'test', value: 123 });
      });

      it('should return null for invalid JSON', async () => {
        const event = { data: 'invalid json' };
        const result = await parseMessage(event);

        expect(result).toBeNull();
      });

      it('should handle empty string', async () => {
        const event = { data: '' };
        const result = await parseMessage(event);

        expect(result).toBeNull();
      });
    });
  });

  describe('closeSocket', () => {
    describe('when socket has close method', () => {
      const mockSocket = {
        close: jest.fn(),
      };

      beforeEach(() => {
        closeSocket(mockSocket);
      });

      it('should call close method', () => {
        expect(mockSocket.close).toHaveBeenCalledTimes(1);
      });
    });

    it.each(INVALID_INPUTS)('should not throw if the socket is %s', (description, socket) => {
      expect(() => closeSocket(socket)).not.toThrow();
    });
  });
});
