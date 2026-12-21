import {
  getLastRouteState,
  saveRouteState,
  clearRouteState,
  restoreLastRoute,
  setupNavigationGuards,
  getStorageKey,
  getHistoryStackKey,
  serializeHistoryStack,
  saveHistoryStack,
  getHistoryStack,
  getModeAwareDefaultRoute,
  trackTabRoutes,
} from 'ee/ai/duo_agents_platform/utils/navigation_state';
import {
  getSessionStorageValue,
  saveSessionStorageValue,
  removeSessionStorageValue,
} from '~/lib/utils/local_storage';
import { duoChatGlobalState } from 'ee/ai/state';
import {
  AGENTIC_CHAT_SHOW_ROUTE,
  CLASSIC_CHAT_SHOW_ROUTE,
  CLOSED_ROUTE,
} from 'ee/ai/duo_agents_platform/router/constants';

jest.mock('~/lib/utils/local_storage', () => ({
  getSessionStorageValue: jest.fn(() => ({ exists: false })),
  saveSessionStorageValue: jest.fn(),
  removeSessionStorageValue: jest.fn(),
}));

describe('Navigation State Utils', () => {
  const mockRoute = {
    name: 'agents_platform_show_route',
    params: { id: '123' },
    path: '/agent-sessions/123',
  };
  const mockRouteState = {
    name: 'agents_platform_show_route',
    params: { id: '123' },
  };
  const mockRouter = {
    push: jest.fn(),
    afterEach: jest.fn(),
    seedNavigationHistory: jest.fn(),
    currentRoute: {},
    navigationHistory: { stack: [{ name: 'chat_route', params: {} }], index: 0 },
  };
  const defaultStorageKey = 'duo_agents_platform_last_route';

  beforeEach(() => {
    jest.clearAllMocks();
    getSessionStorageValue.mockImplementation(() => ({ exists: false }));

    duoChatGlobalState.lastRoutePerTab = {};
    mockRouter.currentRoute = {};
    mockRouter.navigationHistory = { stack: [{ name: 'chat_route', params: {} }], index: 0 };
    duoChatGlobalState.chatMode = 'agentic';
  });

  describe('getStorageKey', () => {
    it.each([
      { context: undefined, expected: defaultStorageKey, description: 'when no context provided' },
      { context: null, expected: defaultStorageKey, description: 'when context is null' },
      {
        context: 'custom_context',
        expected: `${defaultStorageKey}_custom_context`,
        description: 'when context provided',
      },
    ])('returns $expected $description', ({ context, expected }) => {
      expect(getStorageKey(context)).toBe(expected);
    });
  });

  describe('getLastRouteState', () => {
    describe.each([
      { exists: true, value: mockRouteState, expected: mockRouteState },
      { exists: false, expected: null },
    ])('when storage exists: $exists', ({ exists, value, expected }) => {
      beforeEach(() => {
        getSessionStorageValue.mockReturnValue({ exists, value });
      });

      it('returns the stored state or null', () => {
        expect(getLastRouteState()).toBe(expected);
        expect(getSessionStorageValue).toHaveBeenCalledWith(defaultStorageKey);
      });
    });
  });

  describe('saveRouteState', () => {
    it.each([
      {
        name: 'saves route state to sessionStorage when route has name',
        route: mockRoute,
        storageKey: undefined,
        expectedKey: defaultStorageKey,
        expectedValue: mockRouteState,
      },
      {
        name: 'saves route state with custom storage key',
        route: mockRoute,
        storageKey: 'custom_key',
        expectedKey: 'custom_key',
        expectedValue: mockRouteState,
      },
      {
        name: 'saves route state with empty params when params are undefined',
        route: { name: 'test_route', path: '/test' },
        storageKey: undefined,
        expectedKey: defaultStorageKey,
        expectedValue: { name: 'test_route', params: {} },
      },
    ])('$name', ({ route, storageKey, expectedKey, expectedValue }) => {
      saveRouteState(route, storageKey);
      expect(saveSessionStorageValue).toHaveBeenCalledWith(expectedKey, expectedValue);
    });

    describe('when route has no name', () => {
      beforeEach(() => {
        const routeWithoutName = { params: { id: '123' }, path: '/agent-sessions/123' };
        saveRouteState(routeWithoutName);
      });

      it('does not save', () => {
        expect(saveSessionStorageValue).not.toHaveBeenCalled();
      });
    });
  });

  describe('clearRouteState', () => {
    it('removes route state from sessionStorage', () => {
      clearRouteState();
      expect(removeSessionStorageValue).toHaveBeenCalledWith(defaultStorageKey);
    });
  });

  describe('restoreLastRoute', () => {
    const historyStackKey = 'duo_agents_platform_history_stack';

    beforeEach(() => {
      mockRouter.push.mockResolvedValue();
    });

    describe('when the persisted stack has entries', () => {
      const stackEntries = [
        { name: 'agentic_chat_show_route', params: {} },
        { name: 'agents_platform_index_route', params: {} },
        { name: 'agents_platform_show_route', params: { id: '42' } },
      ];

      beforeEach(() => {
        // The last stack entry must match the saved routeState for the
        // stack to be considered fresh (not stale from a prior page).
        getSessionStorageValue.mockImplementation((requestedKey) => {
          if (requestedKey === historyStackKey) {
            return { exists: true, value: stackEntries };
          }
          if (requestedKey === defaultStorageKey) {
            return { exists: true, value: stackEntries[stackEntries.length - 1] };
          }
          return { exists: false };
        });
      });

      it('seeds prior entries without navigating and pushes only the stack tip', async () => {
        await restoreLastRoute(mockRouter, {});

        expect(mockRouter.seedNavigationHistory).toHaveBeenCalledTimes(1);
        expect(mockRouter.seedNavigationHistory).toHaveBeenCalledWith(stackEntries.slice(0, -1));
        expect(mockRouter.push).toHaveBeenCalledTimes(1);
        expect(mockRouter.push).toHaveBeenCalledWith(stackEntries[2]);
      });

      describe('when the stack tip is closed', () => {
        beforeEach(async () => {
          const closedStack = [...stackEntries, { name: CLOSED_ROUTE, params: {} }];
          getSessionStorageValue.mockImplementation((requestedKey) => {
            if (requestedKey === historyStackKey) {
              return { exists: true, value: closedStack };
            }
            if (requestedKey === defaultStorageKey) {
              return { exists: true, value: { name: CLOSED_ROUTE, params: {} } };
            }
            return { exists: false };
          });
          await restoreLastRoute(mockRouter, { defaultRoute: CLOSED_ROUTE });
        });

        it('only pushes CLOSED_ROUTE', () => {
          expect(mockRouter.seedNavigationHistory).toHaveBeenCalledWith(stackEntries);
          expect(mockRouter.push).toHaveBeenCalledTimes(1);
          expect(mockRouter.push).toHaveBeenCalledWith({ name: CLOSED_ROUTE, params: {} });
        });
      });

      it('does not call the single-route fallback', async () => {
        await restoreLastRoute(mockRouter, { isAgenticAvailable: true });

        expect(mockRouter.push).toHaveBeenCalledTimes(1);
      });

      it('registers an afterEach that writes the stack on subsequent navigations', async () => {
        await restoreLastRoute(mockRouter, {});

        const afterEachCallback = mockRouter.afterEach.mock.calls.at(-1)[0];
        saveSessionStorageValue.mockClear();
        afterEachCallback();

        expect(saveSessionStorageValue).toHaveBeenCalledWith(historyStackKey, expect.any(Array));
      });

      it('uses context-suffixed history stack key', async () => {
        getSessionStorageValue.mockImplementation((requestedKey) => {
          if (requestedKey === `${historyStackKey}_side_panel`) {
            return { exists: true, value: stackEntries };
          }
          if (requestedKey === `${defaultStorageKey}_side_panel`) {
            return { exists: true, value: stackEntries[stackEntries.length - 1] };
          }
          return { exists: false };
        });

        await restoreLastRoute(mockRouter, { context: 'side_panel' });

        expect(getSessionStorageValue).toHaveBeenCalledWith(`${historyStackKey}_side_panel`);
        expect(mockRouter.seedNavigationHistory).toHaveBeenCalledWith(stackEntries.slice(0, -1));
        expect(mockRouter.push).toHaveBeenCalledTimes(1);
      });
    });

    describe('when the persisted stack is empty', () => {
      beforeEach(() => {
        getSessionStorageValue.mockImplementation((requestedKey) => {
          if (requestedKey === historyStackKey) {
            return { exists: true, value: [] };
          }
          return { exists: false };
        });
      });

      it('falls through to mode-aware default route', async () => {
        // When the stack is empty the function falls through to the
        // normal route restoration logic so first-visit still works.
        await restoreLastRoute(mockRouter, { isAgenticAvailable: true });

        expect(mockRouter.push).toHaveBeenCalledWith({ name: AGENTIC_CHAT_SHOW_ROUTE });
      });

      it('still registers an afterEach so subsequent navigations are persisted', async () => {
        await restoreLastRoute(mockRouter, {});

        expect(mockRouter.afterEach).toHaveBeenCalled();

        const afterEachCallback = mockRouter.afterEach.mock.calls.at(-1)[0];
        afterEachCallback();

        expect(saveSessionStorageValue).toHaveBeenCalledWith(historyStackKey, expect.any(Array));
      });
    });

    describe('when the persisted stack is stale (tip does not match routeState)', () => {
      const stackEntries = [
        { name: 'agentic_chat_show_route', params: {} },
        { name: 'agents_platform_index_route', params: {} },
      ];

      beforeEach(() => {
        getSessionStorageValue.mockImplementation((requestedKey) => {
          if (requestedKey === historyStackKey) {
            return { exists: true, value: stackEntries };
          }
          // routeState differs from last stack entry
          if (requestedKey === defaultStorageKey) {
            return {
              exists: true,
              value: { name: 'agentic_chat_show_route', params: { id: '99' } },
            };
          }
          return { exists: false };
        });
      });

      it('does not replay the stack', async () => {
        await restoreLastRoute(mockRouter, { isAgenticAvailable: true });

        // Falls through to single-route restoration instead of replaying
        expect(mockRouter.push).toHaveBeenCalledTimes(1);
        expect(mockRouter.push).toHaveBeenCalledWith({
          name: 'agentic_chat_show_route',
          params: { id: '99' },
        });
      });

      it('clears the stale stack from storage', async () => {
        await restoreLastRoute(mockRouter, { isAgenticAvailable: true });

        expect(removeSessionStorageValue).toHaveBeenCalledWith(historyStackKey);
      });
    });

    describe('when restoring the stack tip throws an error', () => {
      const stackEntries = [
        { name: 'agentic_chat_show_route', params: {} },
        { name: 'bad_route', params: {} },
      ];

      beforeEach(() => {
        getSessionStorageValue.mockImplementation((requestedKey) => {
          if (requestedKey === historyStackKey) {
            return { exists: true, value: stackEntries };
          }
          if (requestedKey === defaultStorageKey) {
            return { exists: true, value: stackEntries[stackEntries.length - 1] };
          }
          return { exists: false };
        });

        mockRouter.push
          .mockRejectedValueOnce(new Error('Navigation aborted')) // tip fails
          .mockResolvedValue(); // fallback succeeds
      });

      it('clears the seeded history and corrupt history stack key', async () => {
        await restoreLastRoute(mockRouter, { isAgenticAvailable: true });

        expect(mockRouter.seedNavigationHistory).toHaveBeenLastCalledWith([]);
        expect(removeSessionStorageValue).toHaveBeenCalledWith(historyStackKey);
      });

      it('pushes the mode-aware default route', async () => {
        await restoreLastRoute(mockRouter, { isAgenticAvailable: true });

        expect(mockRouter.push).toHaveBeenCalledWith({ name: AGENTIC_CHAT_SHOW_ROUTE });
      });
    });

    describe('when Duo is disabled', () => {
      const blockedRoute = 'blockedRoute';

      describe('when the panel should auto-expand', () => {
        beforeEach(async () => {
          await restoreLastRoute(mockRouter, {
            blockedRoute,
            shouldShowBlockedState: true,
            autoExpand: true,
          });
        });

        it('navigates to the disabled empty state', () => {
          expect(mockRouter.push).toHaveBeenCalledWith({ name: blockedRoute });
        });
      });

      describe('when the user has dismissed the auto-expand callout', () => {
        beforeEach(async () => {
          await restoreLastRoute(mockRouter, {
            blockedRoute,
            shouldShowBlockedState: true,
            autoExpand: false,
          });
        });

        it('does not force-open the panel', () => {
          expect(mockRouter.push).not.toHaveBeenCalledWith({ name: blockedRoute });
        });
      });

      describe('when the stored route is the default one', () => {
        const defaultRoute = 'defaultRoute';

        beforeEach(() => {
          getSessionStorageValue.mockReturnValue({
            exists: true,
            value: { name: defaultRoute },
          });
        });

        describe('when the saved route matches the default', () => {
          beforeEach(async () => {
            await restoreLastRoute(mockRouter, {
              defaultRoute,
              blockedRoute,
              shouldShowBlockedState: true,
            });
          });

          it('does not force-open the blocked route', () => {
            // A saved route matching defaultRoute means the panel was in its
            // initial/closed state — we must not force-open the blocked view.
            expect(mockRouter.push).not.toHaveBeenCalledWith({ name: blockedRoute });
            expect(mockRouter.push).toHaveBeenCalledWith({ name: defaultRoute });
          });
        });
      });

      describe('when another route was persisted', () => {
        beforeEach(() => {
          getSessionStorageValue.mockReturnValue({
            exists: true,
            value: mockRouteState,
          });
        });

        it('navigates to the disabled empty state regardless', async () => {
          await restoreLastRoute(mockRouter, { blockedRoute, shouldShowBlockedState: true });

          expect(mockRouter.push).toHaveBeenCalledWith({ name: blockedRoute });
        });

        it('clears the history stack', async () => {
          await restoreLastRoute(mockRouter, { blockedRoute, shouldShowBlockedState: true });

          expect(removeSessionStorageValue).toHaveBeenCalledWith(
            'duo_agents_platform_history_stack',
          );
        });
      });

      describe('when there is no saved route but a default route is specified', () => {
        beforeEach(() => {
          getSessionStorageValue.mockReturnValue({ exists: false });
        });

        it('navigates to the default route instead of the blocked route', async () => {
          await restoreLastRoute(mockRouter, {
            defaultRoute: 'closed_route',
            blockedRoute,
            shouldShowBlockedState: true,
          });

          expect(mockRouter.push).toHaveBeenCalledWith({ name: 'closed_route' });
        });
      });
    });

    describe('when a blocked route was saved but the blocked state no longer applies', () => {
      const blockedRoute = 'blockedRoute';
      const defaultRoute = 'defaultRoute';

      const mockStorage = ({ routeState, stack }) => {
        getSessionStorageValue.mockImplementation((requestedKey) => {
          if (requestedKey === historyStackKey && stack) {
            return { exists: true, value: stack };
          }
          if (requestedKey === defaultStorageKey && routeState) {
            return { exists: true, value: routeState };
          }
          return { exists: false };
        });
      };

      describe.each`
        description                                                | routeState                            | stack
        ${'saved route and fresh stack tip are the blocked route'} | ${{ name: blockedRoute, params: {} }} | ${[{ name: 'agentic_chat_show_route', params: {} }, { name: blockedRoute, params: {} }]}
        ${'saved route is the blocked route with no stack'}        | ${{ name: blockedRoute, params: {} }} | ${null}
      `('when $description', ({ routeState, stack }) => {
        beforeEach(() => {
          mockStorage({ routeState, stack });
        });

        it('pushes the default route instead of the blocked route', async () => {
          await restoreLastRoute(mockRouter, {
            defaultRoute,
            blockedRoute,
            shouldShowBlockedState: false,
          });

          expect(mockRouter.push).toHaveBeenCalledTimes(1);
          expect(mockRouter.push).toHaveBeenCalledWith({ name: defaultRoute });
        });

        it('clears the saved route and history stack', async () => {
          await restoreLastRoute(mockRouter, {
            defaultRoute,
            blockedRoute,
            shouldShowBlockedState: false,
          });

          expect(removeSessionStorageValue).toHaveBeenCalledWith(defaultStorageKey);
          expect(removeSessionStorageValue).toHaveBeenCalledWith(historyStackKey);
        });

        it('registers an afterEach so subsequent navigations are persisted', async () => {
          await restoreLastRoute(mockRouter, {
            defaultRoute,
            blockedRoute,
            shouldShowBlockedState: false,
          });

          expect(mockRouter.afterEach).toHaveBeenCalled();

          const afterEachCallback = mockRouter.afterEach.mock.calls.at(-1)[0];
          afterEachCallback();

          expect(saveSessionStorageValue).toHaveBeenCalledWith(historyStackKey, expect.any(Array));
        });
      });

      it('falls back to the agentic chat route with autoExpand and no default route', async () => {
        mockStorage({
          routeState: { name: blockedRoute, params: {} },
          stack: [{ name: blockedRoute, params: {} }],
        });

        await restoreLastRoute(mockRouter, {
          blockedRoute,
          shouldShowBlockedState: false,
          autoExpand: true,
          isAgenticAvailable: true,
        });

        expect(mockRouter.push).toHaveBeenCalledTimes(1);
        expect(mockRouter.push).toHaveBeenCalledWith({ name: AGENTIC_CHAT_SHOW_ROUTE });
      });
    });

    describe('successful navigation', () => {
      beforeEach(() => {
        mockRouter.push.mockResolvedValue();
      });

      describe('with saved route', () => {
        beforeEach(() => {
          getSessionStorageValue.mockReturnValue({
            exists: true,
            value: mockRouteState,
          });
        });

        it('navigates to saved route with default storage key', async () => {
          await restoreLastRoute(mockRouter, {});

          expect(getSessionStorageValue).toHaveBeenCalledWith(defaultStorageKey);
          expect(mockRouter.push).toHaveBeenCalledWith(mockRouteState);
        });

        it('navigates to saved route with custom storage key', async () => {
          await restoreLastRoute(mockRouter, { storageKey: 'custom_key' });

          expect(getSessionStorageValue).toHaveBeenCalledWith('custom_key');
          expect(mockRouter.push).toHaveBeenCalledWith(mockRouteState);
        });

        it('navigates to saved route with custom context', async () => {
          await restoreLastRoute(mockRouter, { context: 'custom_context' });

          expect(getSessionStorageValue).toHaveBeenCalledWith(
            `${defaultStorageKey}_custom_context`,
          );
          expect(mockRouter.push).toHaveBeenCalledWith(mockRouteState);
        });
      });

      describe('without saved route', () => {
        beforeEach(() => {
          getSessionStorageValue.mockReturnValue({
            exists: false,
            value: null,
          });
        });

        describe('when agentic is available', () => {
          beforeEach(async () => {
            await restoreLastRoute(mockRouter, { isAgenticAvailable: true });
          });

          it('reads from the default storage key', () => {
            expect(getSessionStorageValue).toHaveBeenCalledWith(defaultStorageKey);
          });

          it('navigates to agentic route', () => {
            expect(mockRouter.push).toHaveBeenCalledWith({ name: AGENTIC_CHAT_SHOW_ROUTE });
          });
        });

        describe('when agentic is not available', () => {
          beforeEach(async () => {
            await restoreLastRoute(mockRouter, { isAgenticAvailable: false });
          });

          it('reads from the default storage key', () => {
            expect(getSessionStorageValue).toHaveBeenCalledWith(defaultStorageKey);
          });

          it('navigates to classic route', () => {
            expect(mockRouter.push).toHaveBeenCalledWith({ name: CLASSIC_CHAT_SHOW_ROUTE });
          });
        });

        describe('when a custom default route is specified', () => {
          beforeEach(async () => {
            await restoreLastRoute(mockRouter, { defaultRoute: 'custom_route' });
          });

          it('reads from the default storage key', () => {
            expect(getSessionStorageValue).toHaveBeenCalledWith(defaultStorageKey);
          });

          it('navigates to the custom route', () => {
            expect(mockRouter.push).toHaveBeenCalledWith({ name: 'custom_route' });
          });
        });
      });
    });

    describe('when target route matches current route', () => {
      beforeEach(() => {
        getSessionStorageValue.mockReturnValue({ exists: true, value: mockRouteState });
        mockRouter.currentRoute = {
          name: mockRouteState.name,
          params: mockRouteState.params,
        };
      });

      it('does not call router.push', async () => {
        await restoreLastRoute(mockRouter, {});

        expect(mockRouter.push).not.toHaveBeenCalled();
      });

      it('resolves successfully', async () => {
        await expect(restoreLastRoute(mockRouter, {})).resolves.toBeUndefined();
      });
    });

    describe('when target route name matches but params differ', () => {
      beforeEach(() => {
        getSessionStorageValue.mockReturnValue({ exists: true, value: mockRouteState });
        mockRouter.currentRoute = {
          name: mockRouteState.name,
          params: { id: '456' },
        };
        mockRouter.push.mockResolvedValue();
      });

      it('calls router.push with the saved route', async () => {
        await restoreLastRoute(mockRouter, {});

        expect(mockRouter.push).toHaveBeenCalledWith(mockRouteState);
      });
    });

    describe('failed navigation', () => {
      beforeEach(() => {
        getSessionStorageValue.mockReturnValue({ exists: true, value: mockRouteState });
        mockRouter.push.mockRejectedValueOnce(new Error('Navigation failed'));
        mockRouter.push.mockResolvedValueOnce();
      });

      describe('when agentic is available', () => {
        beforeEach(async () => {
          await restoreLastRoute(mockRouter, { isAgenticAvailable: true });
        });

        it('attempts the saved route first', () => {
          expect(mockRouter.push).toHaveBeenCalledWith(mockRouteState);
        });

        it('falls back to agentic route', () => {
          expect(mockRouter.push).toHaveBeenCalledWith({ name: AGENTIC_CHAT_SHOW_ROUTE });
        });

        it('clears the stored route state', () => {
          expect(removeSessionStorageValue).toHaveBeenCalledWith(defaultStorageKey);
        });
      });

      describe('when agentic is not available', () => {
        beforeEach(async () => {
          await restoreLastRoute(mockRouter, { isAgenticAvailable: false });
        });

        it('attempts the saved route first', () => {
          expect(mockRouter.push).toHaveBeenCalledWith(mockRouteState);
        });

        it('falls back to classic route', () => {
          expect(mockRouter.push).toHaveBeenCalledWith({ name: CLASSIC_CHAT_SHOW_ROUTE });
        });

        it('clears the stored route state', () => {
          expect(removeSessionStorageValue).toHaveBeenCalledWith(defaultStorageKey);
        });
      });

      describe('when using a custom context with agentic available', () => {
        beforeEach(async () => {
          await restoreLastRoute(mockRouter, {
            context: 'text_context',
            isAgenticAvailable: true,
          });
        });

        it('attempts the saved route first', () => {
          expect(mockRouter.push).toHaveBeenCalledWith(mockRouteState);
        });

        it('falls back to agentic route', () => {
          expect(mockRouter.push).toHaveBeenCalledWith({ name: AGENTIC_CHAT_SHOW_ROUTE });
        });

        it('clears the context-specific stored route state', () => {
          expect(removeSessionStorageValue).toHaveBeenCalledWith(
            `${defaultStorageKey}_text_context`,
          );
        });
      });

      describe('when a custom default route is specified', () => {
        beforeEach(async () => {
          await restoreLastRoute(mockRouter, { defaultRoute: 'custom_route' });
        });

        it('attempts the saved route first', () => {
          expect(mockRouter.push).toHaveBeenCalledWith(mockRouteState);
        });

        it('falls back to the custom route', () => {
          expect(mockRouter.push).toHaveBeenCalledWith({ name: 'custom_route' });
        });

        it('clears the stored route state', () => {
          expect(removeSessionStorageValue).toHaveBeenCalledWith(defaultStorageKey);
        });
      });
    });
  });

  describe('setupNavigationGuards', () => {
    const setupGuard = (options = {}) => {
      setupNavigationGuards({
        router: mockRouter,
        ...options,
      });
      return mockRouter.afterEach.mock.calls[0][0];
    };

    it('sets up afterEach guard', () => {
      setupGuard();
      expect(mockRouter.afterEach).toHaveBeenCalledWith(expect.any(Function));
    });

    describe('guard behavior', () => {
      let guardFunction;

      beforeEach(() => {
        guardFunction = setupGuard();
      });

      describe('when called', () => {
        beforeEach(() => {
          guardFunction(mockRoute);
        });

        it('saves route state', () => {
          expect(saveSessionStorageValue).toHaveBeenCalledWith(defaultStorageKey, mockRouteState);
        });
      });

      it('saves route state for routes outside agent sessions', () => {
        const otherRoute = { name: 'other_route', params: { id: '123' }, path: '/other-path/123' };
        const expectedState = { name: 'other_route', params: { id: '123' } };

        guardFunction(otherRoute);
        expect(saveSessionStorageValue).toHaveBeenCalledWith(defaultStorageKey, expectedState);
      });
    });

    describe('configuration options', () => {
      it.each([
        {
          name: 'uses custom context storage key for custom context',
          options: { context: 'test_context' },
          expectedKey: `${defaultStorageKey}_test_context`,
        },
        {
          name: 'uses custom storage key when provided',
          options: { storageKey: 'custom_session_key' },
          expectedKey: 'custom_session_key',
        },
        {
          name: 'uses default storage key by default',
          options: {},
          expectedKey: defaultStorageKey,
        },
      ])('$name', ({ options, expectedKey }) => {
        const guardFunction = setupGuard(options);

        guardFunction(mockRoute);

        expect(saveSessionStorageValue).toHaveBeenCalledWith(expectedKey, mockRouteState);
      });
    });

    // Stack-write coverage lives in the restoreLastRoute describe above
    // because the stack-saving afterEach is registered there, not here.
    // setupNavigationGuards only owns the legacy single-route key today.
  });

  describe('getHistoryStackKey', () => {
    it.each([
      {
        context: undefined,
        expected: 'duo_agents_platform_history_stack',
        description: 'when no context provided',
      },
      {
        context: null,
        expected: 'duo_agents_platform_history_stack',
        description: 'when context is null',
      },
      {
        context: 'side_panel',
        expected: 'duo_agents_platform_history_stack_side_panel',
        description: 'when context provided',
      },
    ])('returns $expected $description', ({ context, expected }) => {
      expect(getHistoryStackKey(context)).toBe(expected);
    });
  });

  describe('serializeHistoryStack', () => {
    const buildRouter = ({ stack = [], index = 0 } = {}) => ({
      navigationHistory: { stack, index },
    });

    const buildRoute = (name, params = {}) => ({ name, params, path: `/${name}` });

    describe.each`
      condition                                     | router
      ${'when the stack is empty'}                  | ${buildRouter({ stack: [] })}
      ${'when the stack is not an array'}           | ${buildRouter({ stack: null })}
      ${'when router.navigationHistory is missing'} | ${{ navigationHistory: undefined }}
    `('$condition', ({ router }) => {
      it('returns an empty array', () => {
        expect(serializeHistoryStack(router)).toEqual([]);
      });
    });

    it('serializes a single entry with name and params', () => {
      const router = buildRouter({
        stack: [buildRoute('agentic_chat_show_route')],
        index: 0,
      });

      expect(serializeHistoryStack(router)).toEqual([
        { name: 'agentic_chat_show_route', params: {} },
      ]);
    });

    it('drops forward history beyond the current index', () => {
      const router = buildRouter({
        stack: [
          buildRoute('agentic_chat_show_route'),
          buildRoute('agents_platform_index_route'),
          buildRoute('agents_platform_show_route', { id: '42' }),
        ],
        index: 1,
      });

      expect(serializeHistoryStack(router)).toEqual([
        { name: 'agentic_chat_show_route', params: {} },
        { name: 'agents_platform_index_route', params: {} },
      ]);
    });

    describe('when the cursor is at the tip', () => {
      let router;

      beforeEach(() => {
        router = buildRouter({
          stack: [
            buildRoute('agentic_chat_show_route'),
            buildRoute('agents_platform_index_route'),
            buildRoute('agents_platform_show_route', { id: '42' }),
          ],
          index: 2,
        });
      });

      it('keeps the full stack', () => {
        expect(serializeHistoryStack(router)).toEqual([
          { name: 'agentic_chat_show_route', params: {} },
          { name: 'agents_platform_index_route', params: {} },
          { name: 'agents_platform_show_route', params: { id: '42' } },
        ]);
      });
    });

    it('defaults undefined params to an empty object', () => {
      const router = buildRouter({
        stack: [{ name: 'chat_route', path: '/chat' }],
        index: 0,
      });

      expect(serializeHistoryStack(router)).toEqual([{ name: 'chat_route', params: {} }]);
    });

    it('caps at 200 entries keeping the newest up to the current index', () => {
      const oversizedStack = Array.from({ length: 210 }, (_, i) =>
        buildRoute(`route_${i}`, { i: String(i) }),
      );
      const router = buildRouter({ stack: oversizedStack, index: 209 });

      const result = serializeHistoryStack(router);
      expect(result).toHaveLength(200);
      expect(result[0].name).toBe('route_10');
      expect(result[199].name).toBe('route_209');
    });

    it('filters out transient new-chat routes that cause side effects on replay', () => {
      const router = buildRouter({
        stack: [
          buildRoute('agentic_chat_new_route'),
          buildRoute('agentic_chat_show_route', { id: '1' }),
          buildRoute('classic_chat_new_route'),
          buildRoute('classic_chat_show_route', { id: '2' }),
          buildRoute('mfe_poc_new_route'),
          buildRoute('mfe_poc_route'),
        ],
        index: 5,
      });

      const result = serializeHistoryStack(router);
      expect(result).toEqual([
        { name: 'agentic_chat_show_route', params: { id: '1' } },
        { name: 'classic_chat_show_route', params: { id: '2' } },
        { name: 'mfe_poc_route', params: {} },
      ]);
    });
  });

  describe('saveHistoryStack', () => {
    const storageKey = 'duo_agents_platform_history_stack_side_panel';

    const buildRouter = ({ stack = [], index = 0 } = {}) => ({
      navigationHistory: { stack, index },
    });

    const buildRoute = (name, params = {}) => ({ name, params, path: `/${name}` });

    describe('when the stack is empty', () => {
      beforeEach(() => {
        saveHistoryStack(buildRouter({ stack: [] }), storageKey);
      });

      it('does not write to sessionStorage', () => {
        expect(saveSessionStorageValue).not.toHaveBeenCalled();
      });
    });

    it('writes the serialized stack to sessionStorage', () => {
      const router = buildRouter({
        stack: [buildRoute('agentic_chat_show_route'), buildRoute('agents_platform_index_route')],
        index: 1,
      });

      saveHistoryStack(router, storageKey);

      expect(saveSessionStorageValue).toHaveBeenCalledWith(storageKey, [
        { name: 'agentic_chat_show_route', params: {} },
        { name: 'agents_platform_index_route', params: {} },
      ]);
    });
  });

  describe('getModeAwareDefaultRoute', () => {
    describe('when defaultRoute is provided', () => {
      it('returns defaultRoute', () => {
        expect(getModeAwareDefaultRoute({ defaultRoute: 'custom_route' })).toBe('custom_route');
      });
    });

    describe('when agentic is available and chat mode is agentic', () => {
      beforeEach(() => {
        duoChatGlobalState.chatMode = 'agentic';
      });

      it('returns the agentic route', () => {
        expect(getModeAwareDefaultRoute({ isAgenticAvailable: true })).toBe(
          AGENTIC_CHAT_SHOW_ROUTE,
        );
      });
    });

    describe('when agentic is not available', () => {
      beforeEach(() => {
        duoChatGlobalState.chatMode = 'agentic';
      });

      it('returns the classic route', () => {
        expect(getModeAwareDefaultRoute({ isAgenticAvailable: false })).toBe(
          CLASSIC_CHAT_SHOW_ROUTE,
        );
      });
    });

    describe('when called with no arguments', () => {
      beforeEach(() => {
        duoChatGlobalState.chatMode = 'classic';
      });

      it('returns the classic route', () => {
        expect(getModeAwareDefaultRoute()).toBe(CLASSIC_CHAT_SHOW_ROUTE);
      });
    });
  });

  describe('getHistoryStack', () => {
    const storageKey = 'duo_agents_platform_history_stack_side_panel';

    describe('when the key does not exist', () => {
      beforeEach(() => {
        getSessionStorageValue.mockReturnValue({ exists: false });
      });

      it('returns an empty array', () => {
        expect(getHistoryStack(storageKey)).toEqual([]);
      });
    });

    describe('when the stored value is not an array', () => {
      describe.each([
        { value: null, label: 'null' },
        { value: undefined, label: 'undefined' },
        { value: 'not-an-array', label: 'a string' },
        { value: { stack: [], index: 0 }, label: 'an object (legacy shape)' },
        { value: [], label: 'an empty array' },
      ])('when stored value is $label', ({ value }) => {
        beforeEach(() => {
          getSessionStorageValue.mockReturnValue({ exists: true, value });
        });

        it('returns an empty array', () => {
          expect(getHistoryStack(storageKey)).toEqual([]);
        });
      });
    });

    describe('when an entry is invalid', () => {
      describe.each([
        {
          value: [{ name: 'chat_route' }, { params: {} }],
          label: 'entry without name key',
        },
        {
          value: [{ name: 'chat_route' }, { name: 123 }],
          label: 'entry with non-string name',
        },
        {
          value: [{ name: 'chat_route' }, null],
          label: 'null entry',
        },
      ])('when stack contains $label', ({ value }) => {
        beforeEach(() => {
          getSessionStorageValue.mockReturnValue({ exists: true, value });
        });

        it('returns an empty array', () => {
          expect(getHistoryStack(storageKey)).toEqual([]);
        });
      });
    });

    describe('when the stored stack is valid', () => {
      const validValue = [
        { name: 'agentic_chat_show_route', params: {} },
        { name: 'agents_platform_index_route', params: {} },
        { name: 'agents_platform_show_route', params: { id: '42' } },
      ];

      beforeEach(() => {
        getSessionStorageValue.mockReturnValue({ exists: true, value: validValue });
      });

      it('returns the stack array as-is', () => {
        expect(getHistoryStack(storageKey)).toEqual(validValue);
      });

      it('reads from the correct storage key', () => {
        getHistoryStack(storageKey);

        expect(getSessionStorageValue).toHaveBeenCalledWith(storageKey);
      });
    });
  });

  describe('trackTabRoutes', () => {
    it('stores route path for active tab', () => {
      trackTabRoutes({ name: 'agents_platform_index_route', path: '/agent-sessions/123' });

      expect(duoChatGlobalState.lastRoutePerTab.sessions).toBe('/agent-sessions/123');
    });

    describe('when navigating within same tab', () => {
      beforeEach(() => {
        trackTabRoutes({ name: 'agents_platform_index_route', path: '/agent-sessions/123' });
        trackTabRoutes({ name: 'agents_platform_show_route', path: '/agent-sessions/456' });
      });

      it('updates route', () => {
        expect(duoChatGlobalState.lastRoutePerTab.sessions).toBe('/agent-sessions/456');
      });
    });

    it('tracks routes independently for different tabs', () => {
      trackTabRoutes({ name: 'agents_platform_index_route', path: '/agent-sessions/123' });
      trackTabRoutes({ name: 'agentic_chat_show_route', path: '/chat-route' });

      expect(duoChatGlobalState.lastRoutePerTab).toEqual({
        sessions: '/agent-sessions/123',
        chat: '/chat-route',
      });
    });

    describe('when route has no tab mapping', () => {
      beforeEach(() => {
        trackTabRoutes({ name: 'unknown_route', path: '/agent-sessions/123' });
      });

      it('does not store route', () => {
        expect(duoChatGlobalState.lastRoutePerTab).toEqual({});
      });
    });

    describe('when path is missing', () => {
      beforeEach(() => {
        trackTabRoutes({ name: 'agents_platform_index_route', path: null });
      });

      it('does not store route', () => {
        expect(duoChatGlobalState.lastRoutePerTab).toEqual({});
      });
    });
  });
});
