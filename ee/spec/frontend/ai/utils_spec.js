import {
  DUO_CHAT_COMMAND_CHAT_START,
  DUO_CHAT_COMMAND_INPUT_FOCUS,
  DUO_CHAT_COMMAND_PROMPT_SEND,
} from '@gitlab-mfe/context';
import {
  clearDuoChatCommands,
  sendDuoChatCommand,
  openDuoChatWithAgent,
  generateEventLabelFromText,
  utils,
  setAgenticMode,
  saveDuoAgenticModePreference,
  focusDuoChatInput,
  initializeChatMode,
} from 'ee/ai/utils';
import { CHAT_MODES, duoChatGlobalState } from 'ee/ai/state';
import { setCookie, getCookie } from '~/lib/utils/common_utils';
import { saveStorageValue } from '~/lib/utils/local_storage';
import {
  DUO_AGENTIC_MODE_COOKIE,
  DUO_AGENTIC_MODE_COOKIE_EXPIRATION,
} from 'ee/ai/tanuki_bot/constants';
import { eventHub, SHOW_CHAT, SHOW_NEW_CHAT } from 'ee/ai/events/panel';
import { dispatchDuoChatCommand } from 'ee/ai/duo_chat_host';

jest.mock('ee/ai/duo_chat_host');

jest.mock('~/lib/utils/common_utils', () => ({
  setCookie: jest.fn(),
  getCookie: jest.fn(),
}));

jest.mock('~/lib/utils/local_storage', () => ({
  getStorageValue: jest.fn(() => ({ exists: false })),
  saveStorageValue: jest.fn(),
}));

describe('AI Utils', () => {
  beforeEach(() => {
    duoChatGlobalState.isAgenticAvailable = true;
  });

  afterEach(() => {
    duoChatGlobalState.isAgenticAvailable = false;
  });

  describe('concatStreamedChunks', () => {
    it.each`
      input                        | expected
      ${[]}                        | ${''}
      ${['']}                      | ${''}
      ${[undefined, 'foo']}        | ${''}
      ${['foo', 'bar']}            | ${'foobar'}
      ${['foo', '', 'bar']}        | ${'foo'}
      ${['foo', undefined, 'bar']} | ${'foo'}
      ${['foo', ' ', 'bar']}       | ${'foo bar'}
      ${['foo', 'bar', undefined]} | ${'foobar'}
    `('correctly concatenates streamed chunks', ({ input, expected }) => {
      expect(utils.concatStreamedChunks(input)).toBe(expected);
    });
  });

  describe('sendDuoChatCommand', () => {
    describe('arguments validation', () => {
      it.each`
        question       | resourceId
        ${null}        | ${null}
        ${null}        | ${'1'}
        ${'/feedback'} | ${null}
      `(
        'throws an error if args are question: $question, resourceId: $resourceId',
        ({ question, resourceId }) => {
          expect(() => {
            sendDuoChatCommand({ question, resourceId });
          }).toThrow('Both arguments `question` and `resourceId` are required');
        },
      );

      it('does not throw with valid arguments', () => {
        expect(() => {
          sendDuoChatCommand({ question: '/feedback', resourceId: '1' });
        }).not.toThrow();
      });
    });

    describe('mode preservation', () => {
      let originalRequestIdleCallback;

      beforeEach(() => {
        originalRequestIdleCallback = window.requestIdleCallback;
        window.requestIdleCallback = (callback) => callback();

        duoChatGlobalState.chatMode = CHAT_MODES.CLASSIC;
        duoChatGlobalState.commands = [];

        jest.clearAllMocks();
      });

      afterEach(() => {
        window.requestIdleCallback = originalRequestIdleCallback;
      });

      describe.each`
        mode
        ${CHAT_MODES.CLASSIC}
        ${CHAT_MODES.AGENTIC}
      `('when sending a command in $mode mode', ({ mode }) => {
        beforeEach(() => {
          duoChatGlobalState.chatMode = mode;

          sendDuoChatCommand({ question: '/help', resourceId: '123' });
        });

        it('preserves the mode', () => {
          expect(duoChatGlobalState.chatMode).toBe(mode);

          expect(setCookie).not.toHaveBeenCalled();
        });
      });

      it('uses slash command in classic mode', () => {
        duoChatGlobalState.chatMode = CHAT_MODES.CLASSIC;

        const command = {
          question: '/help',
          resourceId: '123',
          agenticPrompt: 'help me with this',
        };
        sendDuoChatCommand(command);

        expect(duoChatGlobalState.commands).toContainEqual({
          question: '/help',
          resourceId: '123',
          variables: {},
        });
      });

      it('dispatches agenticPrompt as a prompt.send command in agentic mode', () => {
        duoChatGlobalState.chatMode = CHAT_MODES.AGENTIC;
        const agent = { name: 'Planner' };

        sendDuoChatCommand({
          question: '/help',
          resourceId: '123',
          agenticPrompt: 'help me with this',
          agent,
        });

        expect(dispatchDuoChatCommand).toHaveBeenCalledWith(DUO_CHAT_COMMAND_PROMPT_SEND, {
          prompt: 'help me with this',
          agent,
        });
        expect(duoChatGlobalState.commands).toEqual([]);
      });

      describe('when agenticPrompt is not provided', () => {
        beforeEach(() => {
          duoChatGlobalState.chatMode = CHAT_MODES.AGENTIC;
          sendDuoChatCommand({ question: '/help', resourceId: '123' });
        });

        it('falls back to slash command in agentic mode', () => {
          expect(dispatchDuoChatCommand).toHaveBeenCalledWith(DUO_CHAT_COMMAND_PROMPT_SEND, {
            prompt: '/help',
            agent: null,
          });
        });
      });

      it('does not dispatch a command in classic mode', () => {
        duoChatGlobalState.chatMode = CHAT_MODES.CLASSIC;

        sendDuoChatCommand({ question: '/help', resourceId: '123' });

        expect(dispatchDuoChatCommand).not.toHaveBeenCalled();
      });

      describe('when agentic is unavailable', () => {
        beforeEach(() => {
          duoChatGlobalState.chatMode = CHAT_MODES.AGENTIC;
          duoChatGlobalState.isAgenticAvailable = false;
          sendDuoChatCommand({
            question: '/help',
            resourceId: '123',
            agenticPrompt: 'help me with this',
          });
        });

        it('queues the slash command for the classic chat in agentic mode', () => {
          expect(dispatchDuoChatCommand).not.toHaveBeenCalled();
          expect(duoChatGlobalState.commands).toContainEqual({
            question: '/help',
            resourceId: '123',
            variables: {},
          });
        });
      });

      describe('when command validation fails', () => {
        beforeEach(() => {
          duoChatGlobalState.chatMode = CHAT_MODES.AGENTIC;
        });

        it('does not change state', () => {
          expect(() => {
            sendDuoChatCommand({ question: null, resourceId: '123' });
          }).toThrow('Both arguments `question` and `resourceId` are required');

          expect(duoChatGlobalState.chatMode).toBe(CHAT_MODES.AGENTIC);
          expect(setCookie).not.toHaveBeenCalled();
        });
      });

      it('preserves current mode for different command types', () => {
        const commands = [
          { question: '/troubleshoot', resourceId: '1', agenticPrompt: 'troubleshoot this' },
          { question: '/help', resourceId: '2', variables: { foo: 'bar' } },
          { question: 'Custom question', resourceId: '3' },
        ];

        commands.forEach((command) => {
          duoChatGlobalState.chatMode = CHAT_MODES.AGENTIC;

          sendDuoChatCommand(command);

          expect(duoChatGlobalState.chatMode).toBe(CHAT_MODES.AGENTIC);
        });

        expect(setCookie).not.toHaveBeenCalled();
      });
    });

    describe('commands', () => {
      const newCommand = { question: 'new', resourceId: '2', variables: { otherStuff: '' } };
      let originalRequestIdleCallback;

      beforeEach(() => {
        originalRequestIdleCallback = window.requestIdleCallback;
        window.requestIdleCallback = (callback) => callback();
        duoChatGlobalState.chatMode = CHAT_MODES.CLASSIC;
      });

      afterEach(() => {
        duoChatGlobalState.commands = [];
        window.requestIdleCallback = originalRequestIdleCallback;
      });

      it.each`
        commands | text
        ${[]}    | ${'in an empty array'}
        ${[]}    | ${'in an array with items'}
      `('Adds new command to existing classic commands $text', ({ commands }) => {
        duoChatGlobalState.commands = [...commands];
        sendDuoChatCommand(newCommand);
        expect(duoChatGlobalState.commands).toEqual([...commands, newCommand]);
      });
    });
  });

  describe('openDuoChatWithAgent', () => {
    let originalRequestIdleCallback;

    beforeEach(() => {
      originalRequestIdleCallback = window.requestIdleCallback;
      window.requestIdleCallback = (callback) => callback();

      duoChatGlobalState.commands = [];
    });

    afterEach(() => {
      window.requestIdleCallback = originalRequestIdleCallback;
      duoChatGlobalState.commands = [];
    });

    describe('argument validation', () => {
      describe.each`
        agent              | resourceId
        ${null}            | ${null}
        ${null}            | ${'1'}
        ${{ name: 'Foo' }} | ${null}
      `('when agent: $agent, resourceId: $resourceId', ({ agent, resourceId }) => {
        it('throws', () => {
          expect(() => openDuoChatWithAgent({ agent, resourceId })).toThrow(
            'Both arguments `agent` and `resourceId` are required',
          );
        });
      });

      it('does not throw with valid arguments', () => {
        expect(() =>
          openDuoChatWithAgent({ agent: { name: 'Planner' }, resourceId: '1' }),
        ).not.toThrow();
      });
    });

    it('enables agentic mode', () => {
      openDuoChatWithAgent({ agent: { name: 'Planner' }, resourceId: '1' });

      expect(duoChatGlobalState.chatMode).toBe(CHAT_MODES.AGENTIC);
    });

    it('emits SHOW_CHAT to open the chat panel without resetting it', () => {
      const emitSpy = jest.spyOn(eventHub, '$emit');
      openDuoChatWithAgent({ agent: { name: 'Planner' }, resourceId: '1' });

      expect(emitSpy).toHaveBeenCalledWith(SHOW_CHAT);
      expect(emitSpy).not.toHaveBeenCalledWith(SHOW_NEW_CHAT);
    });

    it('dispatches a chat.start command', () => {
      const agent = { name: 'Planner' };
      const additionalContext = [
        { category: 'form_context', content: '{"form_id":"my-form"}', metadata: '{}' },
      ];

      openDuoChatWithAgent({
        agent,
        resourceId: '1',
        welcomeMessage: 'Hello!',
        additionalContext,
      });

      expect(dispatchDuoChatCommand).toHaveBeenCalledWith(DUO_CHAT_COMMAND_CHAT_START, {
        agent,
        welcomeMessage: 'Hello!',
        predefinedPrompts: undefined,
        additionalContext,
      });
    });

    it('pairs each predefined prompt with its tracking label', () => {
      openDuoChatWithAgent({
        agent: { name: 'Planner' },
        resourceId: '1',
        predefinedPrompts: ['How do I fork a project?', 'What is a merge request?'],
        predefinedPromptTrackingLabels: ['fork'],
      });

      expect(dispatchDuoChatCommand).toHaveBeenCalledWith(
        DUO_CHAT_COMMAND_CHAT_START,
        expect.objectContaining({
          predefinedPrompts: [
            { text: 'How do I fork a project?', trackingLabel: 'fork' },
            { text: 'What is a merge request?', trackingLabel: undefined },
          ],
        }),
      );
    });

    it('dispatches without waiting for the browser to be idle', () => {
      window.requestIdleCallback = jest.fn();

      openDuoChatWithAgent({ agent: { name: 'Planner' }, resourceId: '1' });

      expect(dispatchDuoChatCommand).toHaveBeenCalled();
    });
  });

  describe('focusDuoChatInput', () => {
    beforeEach(() => {
      duoChatGlobalState.focusChatInput = false;
    });

    it('dispatches an input.focus command in agentic mode', () => {
      duoChatGlobalState.chatMode = CHAT_MODES.AGENTIC;

      focusDuoChatInput();

      expect(dispatchDuoChatCommand).toHaveBeenCalledWith(DUO_CHAT_COMMAND_INPUT_FOCUS);
      expect(duoChatGlobalState.focusChatInput).toBe(false);
    });

    it('sets the focusChatInput state in classic mode', () => {
      duoChatGlobalState.chatMode = CHAT_MODES.CLASSIC;

      focusDuoChatInput();

      expect(duoChatGlobalState.focusChatInput).toBe(true);
      expect(dispatchDuoChatCommand).not.toHaveBeenCalled();
    });

    describe('when agentic is unavailable', () => {
      beforeEach(() => {
        duoChatGlobalState.chatMode = CHAT_MODES.AGENTIC;
        duoChatGlobalState.isAgenticAvailable = false;
        focusDuoChatInput();
      });

      it('sets the focusChatInput state in agentic mode', () => {
        expect(duoChatGlobalState.focusChatInput).toBe(true);
        expect(dispatchDuoChatCommand).not.toHaveBeenCalled();
      });
    });
  });

  describe('clearDuoChatCommands', () => {
    beforeEach(() => {
      duoChatGlobalState.commands = [
        { question: '/troubleshoot', resourceId: '1' },
        { question: '/action', resourceId: '2' },
      ];
    });

    afterEach(() => {
      duoChatGlobalState.commands = [];
    });

    it('clears all existing commands', () => {
      clearDuoChatCommands();
      expect(duoChatGlobalState.commands).toEqual([]);
    });
  });

  describe('generateEventLabelFromText', () => {
    it.each([
      {
        input: 'What are the main points from this MR discussion?',
        expected: 'what_are_the_main_points_from_this_mr_discussion',
      },
      {
        input: "What's going on with this code?!",
        expected: 'whats_going_on_with_this_code',
      },
      {
        input:
          'A very long string that should be truncated because it exceeds the maximum length of fifty characters',
        expected: 'a_very_long_string_that_should_be_truncated_becaus',
      },
    ])('converts "$input" to "$expected"', ({ input, expected }) => {
      expect(generateEventLabelFromText(input)).toBe(expected);
    });
  });

  describe('saveDuoAgenticModePreference', () => {
    it.each`
      isAgenticMode
      ${true}
      ${false}
    `('calls setCookie with $isAgenticMode value', ({ isAgenticMode }) => {
      saveDuoAgenticModePreference(isAgenticMode);

      expect(setCookie).toHaveBeenCalledWith(DUO_AGENTIC_MODE_COOKIE, isAgenticMode, {
        expires: DUO_AGENTIC_MODE_COOKIE_EXPIRATION,
      });
      expect(setCookie).toHaveBeenCalledTimes(1);
    });

    it.each`
      isAgenticMode
      ${true}
      ${false}
    `('calls saveStorageValue with $isAgenticMode value', ({ isAgenticMode }) => {
      saveDuoAgenticModePreference(isAgenticMode);

      expect(saveStorageValue).toHaveBeenCalledWith(DUO_AGENTIC_MODE_COOKIE, isAgenticMode);
      expect(saveStorageValue).toHaveBeenCalledTimes(1);
    });

    it('saves to both cookie and localStorage', () => {
      saveDuoAgenticModePreference(true);

      expect(setCookie).toHaveBeenCalled();
      expect(saveStorageValue).toHaveBeenCalled();
    });
  });

  describe('setAgenticMode', () => {
    beforeEach(() => {
      duoChatGlobalState.chatMode = CHAT_MODES.CLASSIC;
      jest.clearAllMocks();
    });

    afterEach(() => {
      duoChatGlobalState.chatMode = CHAT_MODES.CLASSIC;
    });

    describe('when agenticMode is true', () => {
      it('does not save to cookie by default', () => {
        setAgenticMode({ agenticMode: true });

        expect(setCookie).not.toHaveBeenCalled();
      });

      describe('when saveCookie is true', () => {
        beforeEach(() => {
          setAgenticMode({ agenticMode: true, saveCookie: true });
        });

        it('saves to cookie', () => {
          expect(setCookie).toHaveBeenCalledWith(DUO_AGENTIC_MODE_COOKIE, true, {
            expires: DUO_AGENTIC_MODE_COOKIE_EXPIRATION,
          });
          expect(setCookie).toHaveBeenCalledTimes(1);
        });
      });
    });

    describe('when agenticMode is false', () => {
      it('does not save to cookie by default', () => {
        setAgenticMode({ agenticMode: false });

        expect(setCookie).not.toHaveBeenCalled();
      });

      describe('when saveCookie is true', () => {
        beforeEach(() => {
          setAgenticMode({ agenticMode: false, saveCookie: true });
        });

        it('saves to cookie', () => {
          expect(setCookie).toHaveBeenCalledWith(DUO_AGENTIC_MODE_COOKIE, false, {
            expires: DUO_AGENTIC_MODE_COOKIE_EXPIRATION,
          });
          expect(setCookie).toHaveBeenCalledTimes(1);
        });
      });
    });

    describe('default parameters', () => {
      describe('when only agenticMode is provided', () => {
        beforeEach(() => {
          setAgenticMode({ agenticMode: false });
        });

        it('defaults saveCookie to false', () => {
          expect(setCookie).not.toHaveBeenCalled();
        });
      });
    });

    describe('chatMode', () => {
      describe('when agenticMode is true', () => {
        beforeEach(() => {
          setAgenticMode({ agenticMode: true });
        });

        it('sets chatMode to AGENTIC', () => {
          expect(duoChatGlobalState.chatMode).toBe(CHAT_MODES.AGENTIC);
        });
      });

      describe('when agenticMode is false', () => {
        beforeEach(() => {
          setAgenticMode({ agenticMode: false });
        });

        it('sets chatMode to CLASSIC', () => {
          expect(duoChatGlobalState.chatMode).toBe(CHAT_MODES.CLASSIC);
        });
      });
    });
  });

  describe('sendDuoChatCommand routing', () => {
    let originalRequestIdleCallback;
    let originalGon;

    beforeEach(() => {
      originalRequestIdleCallback = window.requestIdleCallback;
      window.requestIdleCallback = (callback) => callback();
      originalGon = window.gon;

      duoChatGlobalState.chatMode = CHAT_MODES.AGENTIC;
      duoChatGlobalState.commands = [];

      jest.clearAllMocks();
    });

    afterEach(() => {
      window.requestIdleCallback = originalRequestIdleCallback;
      window.gon = originalGon;
      duoChatGlobalState.chatMode = CHAT_MODES.CLASSIC;
    });

    it('emits SHOW_NEW_CHAT in classic mode', () => {
      const emitSpy = jest.spyOn(eventHub, '$emit');
      duoChatGlobalState.chatMode = CHAT_MODES.CLASSIC;
      sendDuoChatCommand({ question: '/help', resourceId: '123' });

      expect(emitSpy).toHaveBeenCalledWith(SHOW_NEW_CHAT);
    });

    it('emits SHOW_CHAT in agentic mode, so the panel is not reset', () => {
      const emitSpy = jest.spyOn(eventHub, '$emit');
      duoChatGlobalState.chatMode = CHAT_MODES.AGENTIC;
      sendDuoChatCommand({ question: '/help', resourceId: '123' });

      expect(emitSpy).toHaveBeenCalledWith(SHOW_CHAT);
      expect(emitSpy).not.toHaveBeenCalledWith(SHOW_NEW_CHAT);
    });

    it('dispatches without waiting for the browser to be idle in agentic mode', () => {
      window.requestIdleCallback = jest.fn();
      duoChatGlobalState.chatMode = CHAT_MODES.AGENTIC;
      sendDuoChatCommand({ question: '/help', resourceId: '123' });

      expect(dispatchDuoChatCommand).toHaveBeenCalledWith(DUO_CHAT_COMMAND_PROMPT_SEND, {
        prompt: '/help',
        agent: null,
      });
    });

    it('preserves the current mode', () => {
      duoChatGlobalState.chatMode = CHAT_MODES.AGENTIC;
      sendDuoChatCommand({ question: '/help', resourceId: '123' });

      expect(duoChatGlobalState.chatMode).toBe(CHAT_MODES.AGENTIC);
    });
  });

  describe('chatMode initialization from cookie', () => {
    afterEach(() => {
      window.gon = {};
    });

    describe('when agentic chat is always enabled', () => {
      beforeEach(() => {
        window.gon = { features: {} };
      });

      describe('when no cookie is set', () => {
        beforeEach(() => {
          getCookie.mockReturnValue(undefined);
          initializeChatMode();
        });

        it('defaults to agentic mode', () => {
          expect(duoChatGlobalState.chatMode).toBe(CHAT_MODES.AGENTIC);
        });
      });

      describe('when cookie is empty string', () => {
        beforeEach(() => {
          getCookie.mockReturnValue('');
          initializeChatMode();
        });

        it('defaults to agentic mode', () => {
          expect(duoChatGlobalState.chatMode).toBe(CHAT_MODES.AGENTIC);
        });
      });

      describe('when cookie is explicitly set to false', () => {
        beforeEach(() => {
          getCookie.mockReturnValue('false');
          initializeChatMode();
        });

        it('uses classic mode', () => {
          expect(duoChatGlobalState.chatMode).toBe(CHAT_MODES.CLASSIC);
        });
      });

      describe('when cookie is set to true', () => {
        beforeEach(() => {
          getCookie.mockReturnValue('true');
          initializeChatMode();
        });

        it('uses agentic mode', () => {
          expect(duoChatGlobalState.chatMode).toBe(CHAT_MODES.AGENTIC);
        });
      });
    });
  });
});
