import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { parseBoolean } from '@gitlab/frontend-utils';
import { createDuoChatChannel } from '@gitlab-mfe/context';
import { createRouter } from 'ee/ai/duo_agents_platform/router/ai_panel_router';
import { AGENT_PLATFORM_SIDE_PANEL_PAGE } from 'ee/ai/duo_agents_platform/constants';
import { isMfePocEnabled } from 'ee/ai/duo_agents_platform/router/utils';
import { initLazyHandRaiseLeadModal } from 'ee/hand_raise_leads/hand_raise_lead/init_lazy_hand_raise_lead_modal';
import { setAgenticMode } from 'ee/ai/utils';
import { duoChatGlobalState } from 'ee/ai/state';
import { parseChatPanelConfig, buildChatConfiguration } from 'ee/ai/utils/chat_panel_config';
import { DuoChatPluginRegistry } from 'ee/ai/duo_agentic_chat';
import { initializePlugins } from 'ee/ai/duo_agentic_chat/plugins';
import { captureExceptionForDuoChat } from 'ee/ai/duo_agentic_chat/observability/sentry_utils';
import { connectDuoChat } from 'ee/ai/duo_chat_host';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import store from './tanuki_bot/store';
import { createApolloProvider } from './graphql';
import AiPanelRoot from './components/ai_panel_root.vue';

export function initDuoPanel() {
  const el = document.getElementById('duo-chat-panel');

  if (!el) {
    return false;
  }

  const isHandRaiseLeadAvailable = initLazyHandRaiseLeadModal(el);

  // Read straight from the dataset: parseChatPanelConfig is the shared chat
  // contract and the MFE PoC settings are not part of it.
  const mfeSettings = {
    mfeLocalMode: parseBoolean(el.dataset.mfeLocalMode),
    mfeServerOrigin: el.dataset.mfeServerOrigin,
  };

  const config = parseChatPanelConfig(el, { isHandRaiseLeadAvailable });
  const { scope, shouldShowBlockedState } = config;
  // The raw data-* attributes, for the Duo Chat MFE: it parses them itself, and the
  // element is gone once the panel mounts.
  const duoChatPanelData = { ...el.dataset };

  duoChatGlobalState.isAgenticAvailable = config.defaultProps.isAgenticAvailable;

  if (config.forceAgenticModeForCoreDuoUsers) {
    setAgenticMode({ agenticMode: true, saveCookie: true });
  }

  // Registered before the panel mounts: the registry is not reactive, so a plugin
  // added after this point would not be picked up.
  const duoChatPluginRegistry = new DuoChatPluginRegistry();
  initializePlugins(duoChatPluginRegistry);

  const duoChatChannel = createDuoChatChannel({
    onError: (error, { kind, message }) =>
      captureExceptionForDuoChat(error, { extra: { kind, message } }),
  });
  connectDuoChat(duoChatChannel);

  Vue.use(VueApollo);

  const apolloProvider = createApolloProvider();

  // Configure chat-specific values in a single configuration object
  const chatConfiguration = buildChatConfiguration(config);

  const router = createRouter('/', AGENT_PLATFORM_SIDE_PANEL_PAGE, {
    ...chatConfiguration,
    autoExpand: config.autoExpand,
    isMfePocEnabled: isMfePocEnabled(mfeSettings),
  });

  return initVueApp({
    el,
    name: 'DuoPanel',
    store: store(),
    router,
    apolloProvider,
    provide: {
      isSidePanelView: true,
      webSearchAllowedForGroup: config.webSearchAllowedForGroup,
      webSearchRequestable: config.webSearchRequestable,
      fileAttachmentsAllowed: config.fileAttachmentsAllowed,
      currentProjectId: config.defaultProps.projectId || '',
      // Inject chat configuration directly to components that need it
      chatConfiguration,
      duoChatPluginRegistry,
      duoChatChannel,
      duoChatPanelData,
    },
    component: AiPanelRoot,
    props: {
      panelProps: {
        name: 'AiPanel',
        userId: scope.userId,
        projectId: scope.projectId,
        namespaceId: scope.namespaceId,
        rootNamespaceId: scope.rootNamespaceId,
        metadata: scope.metadata,
        userModelSelectionEnabled: scope.userModelSelectionEnabled,
        chatDisabledReason: scope.chatDisabledReason,
        shouldShowBlockedState,
        ...mfeSettings,
      },
      defaultResourceId: scope.resourceId,
    },
  });
}
