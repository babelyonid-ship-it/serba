import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { shallowMount } from '@vue/test-utils';
import { visitUrlWithAlerts } from '@gitlab/frontend-utils';
import MockAdapter from 'axios-mock-adapter';
import createMockApollo from 'helpers/mock_apollo_helper';
import { updateApplicationSettings } from '~/rest_api';
import { createAlert } from '~/alert';
import axios from '~/lib/utils/axios_utils';
import { HTTP_STATUS_OK } from '~/lib/utils/http_status';
import AiCommonSettings from 'ee/ai/settings/components/ai_common_settings.vue';
import AiGtewayUrlInputForm from 'ee/ai/settings/components/ai_gateway_url_input_form.vue';
import AiGatewayTimeoutInputForm from 'ee/ai/settings/components/ai_gateway_timeout_input_form.vue';
import DuoAgentPlatformServiceUrlInputForm from 'ee/ai/settings/components/duo_agent_platform_service_url_input_form.vue';
import DuoAgentPlatformSecurityForm from 'ee/ai/settings/components/duo_agent_platform_security_form.vue';
import CodeSuggestionsConnectionForm from 'ee/ai/settings/components/code_suggestions_connection_form.vue';
import AiModelsForm from 'ee/ai/settings/components/ai_models_form.vue';
import AiAdminSettings from 'ee/ai/settings/pages/ai_admin_settings.vue';
import NetworkAccessSettings from 'ee/ai/settings/components/network_access_settings.vue';
import ExecutionEnvironmentSandboxForm from 'ee/ai/settings/components/execution_environment_sandbox_form.vue';
import DuoProjectMemoryForm from 'ee/ai/settings/components/duo_project_memory_form.vue';
import DuoWebSearchForm from 'ee/ai/settings/components/duo_web_search_form.vue';
import MissingSelfHostedModelsAlert from 'ee/ai/settings/components/missing_self_hosted_models_alert.vue';
import waitForPromises from 'helpers/wait_for_promises';
import { AVAILABILITY_OPTIONS, AI_GATEWAY_TIMEOUT_SECONDS_DEFAULT } from 'ee/ai/settings/constants';
import getDuoSettingsQuery from 'ee/ai/graphql/get_ai_settings.query.graphql';
import updateAiSettingsMutation from 'ee/ai/graphql/update_ai_settings.mutation.graphql';
import DuoExpandedLoggingForm from 'ee/ai/settings/components/duo_expanded_logging_form.vue';
import DuoTokenUsageTrackingForm from 'ee/ai/settings/components/duo_token_usage_tracking_form.vue';
import DuoAuditEventStreamingForm from 'ee/ai/settings/components/duo_audit_event_streaming_form.vue';
import DuoChatHistoryExpirationForm from 'ee/ai/settings/components/duo_chat_history_expiration.vue';
import DuoWorkflowFileAttachmentsForm from 'ee/ai/settings/components/duo_workflow_file_attachments_form.vue';
import { mockAgentStatuses, expectedFilteredAgentStatuses } from '../../mocks';

jest.mock('~/rest_api');
jest.mock('@gitlab/frontend-utils', () => ({
  ...jest.requireActual('@gitlab/frontend-utils'),
  visitUrlWithAlerts: jest.fn(),
}));
jest.mock('~/alert');

Vue.use(VueApollo);

let wrapper;
let axiosMock;

const aiGatewayTimeoutSeconds = 120;
const aiGatewayUrl = 'http://localhost:5052';
const duoAgentPlatformServiceUrl = 'localhost:50052';
const selfHostedDuoAgentPlatformServiceSecure = false;
const toggleBetaModelsPath = '/admin/ai/duo_self_hosted/terms_and_condition';
const getAiSettingsSuccessHandler = jest.fn().mockResolvedValue({
  data: {
    duoSettings: {
      aiGatewayUrl,
      aiGatewayTimeoutSeconds,
      duoCoreFeaturesEnabled: false,
      duoCliEnabled: true,
      duoAgentPlatformServiceUrl,
      selfHostedDuoAgentPlatformServiceSecure,
    },
  },
});
const updateAiSettingsSuccessHandler = jest.fn().mockResolvedValue({
  data: {
    duoSettingsUpdate: {
      aiGatewayUrl: 'http://new-aigw-url.com',
      aiGatewayTimeoutSeconds: 300,
      duoAgentPlatformServiceUrl: 'new-duo-agent-platform-url:50052',
      selfHostedDuoAgentPlatformServiceSecure: false,
      errors: [],
    },
  },
});

const createComponent = async ({
  props = {},
  provide = {},
  apolloHandlers = [
    [getDuoSettingsQuery, getAiSettingsSuccessHandler],
    [updateAiSettingsMutation, updateAiSettingsSuccessHandler],
  ],
} = {}) => {
  const mockApollo = createMockApollo(apolloHandlers);

  wrapper = shallowMount(AiAdminSettings, {
    apolloProvider: mockApollo,
    propsData: {
      redirectPath: '/admin/application_settings',
      duoProVisible: true,
      ...props,
    },
    provide: {
      duoAvailability: AVAILABILITY_OPTIONS.DEFAULT_ON,
      disabledDirectConnectionMethod: false,
      betaSelfHostedModelsEnabled: false,
      canUpdateSelfHostedModelSettings: true,
      canManageAigwTimeout: true,
      canConfigureAiLogging: true,
      enabledExpandedLogging: false,
      aiAuditEventsStreamingEnabled: false,
      showAiAuditEventsStreamingSetting: true,
      duoTokenUsageTrackingEnabled: true,
      toggleBetaModelsPath,
      exposeDuoAgentPlatformServiceUrl: false,
      duoChatExpirationDays: 30,
      duoChatExpirationColumn: 'last_updated_at',
      duoCoreFeaturesEnabled: false,
      initialDuoCliEnabled: true,
      initialMinimumAccessLevelExecuteAsync: 30,
      initialMinimumAccessLevelExecuteSync: 30,
      initialDuoTemplateProject: null,
      glFeatures: {},
      includeRecommendedAllowedDomains: false,
      allowAllUnixSockets: false,
      allowProjectExtension: true,
      requireSandbox: false,
      initialDuoProjectMemoryEnabled: false,
      duoProjectMemoryAvailable: false,
      initialDuoWorkflowFileAttachmentsEnabled: false,
      initialWebSearchEnabled: false,
      duoInstanceModelSelectionPath: '/admin/gitlab_duo/model_selection',
      showGitlabManagedModelAlert: false,
      ...provide,
    },
  });

  await waitForPromises();
};

const findAiCommonSettings = () => wrapper.findComponent(AiCommonSettings);
const findCodeSuggestionsConnectionForm = () =>
  wrapper.findComponent(CodeSuggestionsConnectionForm);
const findAiModelsForm = () => wrapper.findComponent(AiModelsForm);
const findAiGatewayUrlInputForm = () => wrapper.findComponent(AiGtewayUrlInputForm);
const findAiGatewayTimeoutInputForm = () => wrapper.findComponent(AiGatewayTimeoutInputForm);
const findDuoAgentPlatformServiceUrlInputForm = () =>
  wrapper.findComponent(DuoAgentPlatformServiceUrlInputForm);
const findDuoExpandedLoggingForm = () => wrapper.findComponent(DuoExpandedLoggingForm);
const findDuoTokenUsageTrackingForm = () => wrapper.findComponent(DuoTokenUsageTrackingForm);
const findDuoAuditEventStreamingForm = () => wrapper.findComponent(DuoAuditEventStreamingForm);
const findDuoChatHistoryExpirationForm = () => wrapper.findComponent(DuoChatHistoryExpirationForm);
const findDuoAgentPlatformSecurityForm = () => wrapper.findComponent(DuoAgentPlatformSecurityForm);
const findHostingHeader = () => wrapper.find('[data-testid="hosting-subsection-header"]');
const findHostingDescription = () => wrapper.find('[data-testid="hosting-subsection-description"]');
const findNetworkAccessSettings = () => wrapper.findComponent(NetworkAccessSettings);
const findExecutionEnvironmentSandboxForm = () =>
  wrapper.findComponent(ExecutionEnvironmentSandboxForm);
const findDuoProjectMemoryForm = () => wrapper.findComponent(DuoProjectMemoryForm);
const findDuoWebSearchForm = () => wrapper.findComponent(DuoWebSearchForm);
const findMissingSelfHostedModelsAlert = () => wrapper.findComponent(MissingSelfHostedModelsAlert);
const findDuoWorkflowFileAttachmentsForm = () =>
  wrapper.findComponent(DuoWorkflowFileAttachmentsForm);
const duoWorkflowFileAttachmentsOnProvide = { glFeatures: { dapWebChatFileAttachments: true } };

describe('AiAdminSettings', () => {
  beforeEach(async () => {
    await createComponent();
  });

  describe('UI', () => {
    it('renders the component', () => {
      expect(wrapper.exists()).toBe(true);
    });

    it('renders the hosting section header', () => {
      expect(findHostingHeader().text()).toBe('Hosting');
    });

    it('renders the hosting section description', () => {
      expect(findHostingDescription().text()).toBe(
        'Define how your GitLab instance communicates with AI infrastructure.',
      );
    });

    it('passes correct props to AiCommonSettings', () => {
      expect(findAiCommonSettings().props()).toEqual({
        hasParentFormChanged: false,
        isSaving: false,
      });
    });
  });

  describe('getDuoSettings query', () => {
    it('is called on mount', () => {
      expect(getAiSettingsSuccessHandler).toHaveBeenCalledTimes(1);
    });

    it('passes correct value to input forms', async () => {
      await createComponent({
        provide: { exposeDuoAgentPlatformServiceUrl: true },
      });

      expect(findAiGatewayUrlInputForm().props('value')).toBe(aiGatewayUrl);
      expect(findAiGatewayTimeoutInputForm().props('value')).toBe(aiGatewayTimeoutSeconds);
      expect(findDuoAgentPlatformSecurityForm().props('value')).toBe(
        selfHostedDuoAgentPlatformServiceSecure,
      );
      expect(findDuoAgentPlatformServiceUrlInputForm().props('value')).toBe(
        duoAgentPlatformServiceUrl,
      );
    });

    describe('when the query fails', () => {
      beforeEach(async () => {
        await createComponent({
          provide: { exposeDuoAgentPlatformServiceUrl: true },
          apolloHandlers: [
            [getDuoSettingsQuery, jest.fn().mockRejectedValue(new Error('GraphQL error'))],
            [updateAiSettingsMutation, updateAiSettingsSuccessHandler],
          ],
        });
      });

      it('renders gracefully with default values', () => {
        expect(findAiCommonSettings().exists()).toBe(true);
        expect(findAiGatewayUrlInputForm().props('value')).toBe('');
        expect(findAiGatewayTimeoutInputForm().props('value')).toBe(
          AI_GATEWAY_TIMEOUT_SECONDS_DEFAULT,
        );
        expect(findDuoAgentPlatformSecurityForm().props('value')).toBe(false);
        expect(findDuoAgentPlatformServiceUrlInputForm().props('value')).toBe('');
      });

      it('shows an error alert', () => {
        expect(createAlert).toHaveBeenCalledWith(
          expect.objectContaining({
            message: 'An error occurred while loading GitLab Duo settings. Please try again.',
            captureError: true,
          }),
        );
      });
    });
  });

  describe('updateSettings', () => {
    describe('when the setting changed', () => {
      beforeEach(() => {
        updateApplicationSettings.mockResolvedValue();
      });

      it('sends duo_code_suggestions_availability', async () => {
        await findAiCommonSettings().vm.$emit('submit', {
          duoAvailability: AVAILABILITY_OPTIONS.DEFAULT_ON,
          duoCodeSuggestionsAvailability: false,
          foundationalAgentsStatuses: mockAgentStatuses,
          selectedFoundationalFlowIds: [],
          namespaceAccessRules: [],
        });
        await waitForPromises();

        expect(updateApplicationSettings).toHaveBeenCalledWith(
          expect.objectContaining({ duo_code_suggestions_availability: false }),
        );
      });
    });

    it('calls updateApplicationSettings with correct params', async () => {
      updateApplicationSettings.mockResolvedValue();
      await findAiCommonSettings().vm.$emit('submit', {
        duoAvailability: AVAILABILITY_OPTIONS.DEFAULT_OFF,
        experimentFeaturesEnabled: false,
        duoCoreFeaturesEnabled: false,
        duoCliEnabled: true,
        promptCacheEnabled: true,
        foundationalAgentsEnabled: true,
        duoRemoteFlowsAvailability: false,
        duoFoundationalFlowsAvailability: false,
        duoScheduledTriggersAvailability: false,
        duoCustomAgentsAvailability: true,
        duoCustomFlowsAvailability: true,
        duoExternalAgentsAvailability: true,
        duoWorkflowsDefaultImageRegistry: 'registry.example.com',
        foundationalAgentsStatuses: mockAgentStatuses,
        selectedFoundationalFlowIds: [],
        duoAgentPlatformEnabled: true,
        namespaceAccessRules: [{ throughNamespace: { id: 1 }, features: ['duo_classic'] }],
        minimumAccessLevelExecuteSync: 30,
        minimumAccessLevelExecuteAsync: 30,
        includeRecommendedAllowedDomains: false,
        allowAllUnixSockets: false,
        allowProjectExtension: true,
      });

      const transformedFilteredAgentStatuses = expectedFilteredAgentStatuses.map((agent) => ({
        reference: agent.reference,
        enabled: agent.enabled,
      }));

      expect(updateApplicationSettings).toHaveBeenCalledTimes(1);
      expect(updateApplicationSettings).toHaveBeenCalledWith({
        duo_availability: AVAILABILITY_OPTIONS.DEFAULT_OFF,
        instance_level_ai_beta_features_enabled: false,
        model_prompt_cache_enabled: true,
        duo_remote_flows_availability: false,
        duo_foundational_flows_availability: false,
        duo_scheduled_automations_availability: false,
        duo_custom_agents_availability: true,
        duo_custom_flows_availability: true,
        duo_external_agents_availability: true,
        duo_workflows_default_image_registry: 'registry.example.com',
        duo_namespace_access_rules: [{ through_namespace: { id: 1 }, features: ['duo_classic'] }],
        enabled_foundational_flows: [],
        disabled_direct_code_suggestions: false,
        enabled_expanded_logging: false,
        ai_audit_events_streaming_enabled: false,
        duo_token_usage_tracking_enabled: true,
        duo_chat_expiration_days: 30,
        duo_chat_expiration_column: 'last_updated_at',
        duo_agent_platform_enabled: true,
        foundational_agents_default_enabled: true,
        foundational_agents_statuses: transformedFilteredAgentStatuses,
        duo_template_project_id: null,
      });
    });

    describe('when a project is set', () => {
      beforeEach(() => {
        updateApplicationSettings.mockResolvedValue();
      });

      it('includes the template project id', async () => {
        await findAiCommonSettings().vm.$emit('submit', {
          duoTemplateProject: { id: 42, name: 'My Template', fullPath: 'group/my-template' },
        });
        await waitForPromises();

        expect(updateApplicationSettings).toHaveBeenCalledWith(
          expect.objectContaining({ duo_template_project_id: 42 }),
        );
      });
    });

    describe('when no project is set', () => {
      beforeEach(() => {
        updateApplicationSettings.mockResolvedValue();
      });

      it('sends null for duo_template_project_id', async () => {
        await findAiCommonSettings().vm.$emit('submit', { duoTemplateProject: null });
        await waitForPromises();

        expect(updateApplicationSettings).toHaveBeenCalledWith(
          expect.objectContaining({ duo_template_project_id: null }),
        );
      });
    });

    describe('without namespace access rules', () => {
      describe('when undefined', () => {
        beforeEach(() => {
          updateApplicationSettings.mockResolvedValue();
        });

        it('does not include duo_namespace_access_rules', async () => {
          await findAiCommonSettings().vm.$emit('submit', { namespaceAccessRules: undefined });
          await waitForPromises();

          expect(updateApplicationSettings).toHaveBeenCalledTimes(1);
          expect(updateApplicationSettings).toHaveBeenCalledWith(
            expect.not.objectContaining({
              duo_namespace_access_rules: expect.anything(),
            }),
          );
        });
      });

      describe('when empty', () => {
        beforeEach(() => {
          updateApplicationSettings.mockResolvedValue();
        });

        it('does include duo_namespace_access_rules', async () => {
          await findAiCommonSettings().vm.$emit('submit', { namespaceAccessRules: [] });
          await waitForPromises();

          expect(updateApplicationSettings).toHaveBeenCalledTimes(1);
          expect(updateApplicationSettings).toHaveBeenCalledWith(
            expect.objectContaining({
              duo_namespace_access_rules: [],
            }),
          );
        });
      });

      it('handles global rule with null throughNamespace correctly', async () => {
        updateApplicationSettings.mockResolvedValue();
        await findAiCommonSettings().vm.$emit('submit', {
          namespaceAccessRules: [{ throughNamespace: null, features: ['duo_classic'] }],
        });
        await waitForPromises();

        expect(updateApplicationSettings).toHaveBeenCalledTimes(1);
        expect(updateApplicationSettings).toHaveBeenCalledWith(
          expect.objectContaining({
            duo_namespace_access_rules: [{ through_namespace: null, features: ['duo_classic'] }],
          }),
        );
      });
    });

    describe('when AI settings have changed', () => {
      describe('with canUpdateSelfHostedModelSettings true', () => {
        it('updates aiGatewayUrl', async () => {
          const newAiGatewayUrl = 'http://new-ai-gateway-url.com';

          await findAiGatewayUrlInputForm().vm.$emit('change', newAiGatewayUrl);

          await findAiCommonSettings().vm.$emit('submit', {
            duoCoreFeaturesEnabled: false,
          });

          expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
            input: {
              aiGatewayUrl: 'http://new-ai-gateway-url.com',
              aiGatewayTimeoutSeconds: 120,
              duoAgentPlatformServiceUrl: 'localhost:50052',
              selfHostedDuoAgentPlatformServiceSecure: false,
              duoCoreFeaturesEnabled: false,
            },
          });
        });

        it('updates duoAgentPlatformServiceUrl', async () => {
          await createComponent({ provide: { exposeDuoAgentPlatformServiceUrl: true } });
          const newDuoAgentPlatformServiceUrl = 'new-duo-agent-platform-url:50052';

          await findDuoAgentPlatformServiceUrlInputForm().vm.$emit(
            'change',
            newDuoAgentPlatformServiceUrl,
          );

          await findAiCommonSettings().vm.$emit('submit', {
            duoCoreFeaturesEnabled: false,
          });

          expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
            input: {
              aiGatewayUrl: 'http://localhost:5052',
              aiGatewayTimeoutSeconds: 120,
              duoAgentPlatformServiceUrl: 'new-duo-agent-platform-url:50052',
              selfHostedDuoAgentPlatformServiceSecure: false,
              duoCoreFeaturesEnabled: false,
            },
          });
        });

        describe('when changed', () => {
          beforeEach(async () => {
            await createComponent({ provide: { exposeDuoAgentPlatformServiceUrl: true } });
          });

          it('updates selfHostedDuoAgentPlatformServiceSecure', async () => {
            await findDuoAgentPlatformSecurityForm().vm.$emit('secure-change', true);
            await findAiCommonSettings().vm.$emit('submit', {
              duoCoreFeaturesEnabled: false,
            });

            expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
              input: {
                aiGatewayUrl: 'http://localhost:5052',
                aiGatewayTimeoutSeconds: 120,
                duoAgentPlatformServiceUrl: 'localhost:50052',
                selfHostedDuoAgentPlatformServiceSecure: true,
                duoCoreFeaturesEnabled: false,
              },
            });
          });
        });

        it('updates aiGatewayTimeoutSeconds', async () => {
          const newTimeout = 300;

          await findAiGatewayTimeoutInputForm().vm.$emit('change', newTimeout);

          await findAiCommonSettings().vm.$emit('submit', {
            duoCoreFeaturesEnabled: false,
          });

          expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
            input: {
              aiGatewayUrl: 'http://localhost:5052',
              aiGatewayTimeoutSeconds: newTimeout,
              duoAgentPlatformServiceUrl: 'localhost:50052',
              selfHostedDuoAgentPlatformServiceSecure: false,
              duoCoreFeaturesEnabled: false,
            },
          });
        });

        describe('when both change', () => {
          let newAiGatewayUrl;
          let newDuoAgentPlatformServiceUrl;

          beforeEach(async () => {
            await createComponent({ provide: { exposeDuoAgentPlatformServiceUrl: true } });
            newAiGatewayUrl = 'http://new-ai-gateway-url.com';
            newDuoAgentPlatformServiceUrl = 'new-duo-agent-platform-url:50052';
          });

          it('updates both aiGatewayUrl and duoAgentPlatformServiceUrl', async () => {
            await findAiGatewayUrlInputForm().vm.$emit('change', newAiGatewayUrl);
            await findDuoAgentPlatformServiceUrlInputForm().vm.$emit(
              'change',
              newDuoAgentPlatformServiceUrl,
            );

            await findAiCommonSettings().vm.$emit('submit', {
              duoCoreFeaturesEnabled: false,
            });

            expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
              input: {
                aiGatewayUrl: 'http://new-ai-gateway-url.com',
                aiGatewayTimeoutSeconds: 120,
                duoAgentPlatformServiceUrl: 'new-duo-agent-platform-url:50052',
                selfHostedDuoAgentPlatformServiceSecure: false,
                duoCoreFeaturesEnabled: false,
              },
            });
          });
        });
      });

      describe('with canUpdateSelfHostedModelSettings false', () => {
        beforeEach(() => {
          createComponent({ provide: { canUpdateSelfHostedModelSettings: false } });
        });

        it('does not update self-hosted models settings', async () => {
          await findAiCommonSettings().vm.$emit('submit', {
            duoCoreFeaturesEnabled: true,
          });

          expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
            input: {
              aiGatewayTimeoutSeconds: expect.any(Number),
              duoCoreFeaturesEnabled: true,
            },
          });
        });
      });

      describe('with canUpdateSelfHostedModelSettings false and canManageAigwTimeout false', () => {
        beforeEach(() => {
          createComponent({
            provide: { canUpdateSelfHostedModelSettings: false, canManageAigwTimeout: false },
          });
        });

        it.each([
          'aiGatewayUrl',
          'duoAgentPlatformServiceUrl',
          'selfHostedDuoAgentPlatformServiceSecure',
          'aiGatewayTimeoutSeconds',
        ])('does not update %s', async () => {
          await findAiCommonSettings().vm.$emit('submit', {
            duoCoreFeaturesEnabled: true,
          });

          expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
            input: {
              duoCoreFeaturesEnabled: true,
            },
          });
        });
      });

      it('updates duoCoreFeaturesEnabled', async () => {
        await findAiCommonSettings().vm.$emit('submit', {
          duoCoreFeaturesEnabled: true,
        });

        expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
          input: {
            aiGatewayUrl: 'http://localhost:5052',
            aiGatewayTimeoutSeconds: 120,
            duoAgentPlatformServiceUrl: 'localhost:50052',
            selfHostedDuoAgentPlatformServiceSecure: false,
            duoCoreFeaturesEnabled: true,
          },
        });
      });

      it('updates duoCliEnabled', async () => {
        await findAiCommonSettings().vm.$emit('submit', {
          duoCoreFeaturesEnabled: false,
          duoCliEnabled: false,
        });

        expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
          input: {
            aiGatewayUrl: 'http://localhost:5052',
            aiGatewayTimeoutSeconds: 120,
            duoAgentPlatformServiceUrl: 'localhost:50052',
            selfHostedDuoAgentPlatformServiceSecure: false,
            duoCoreFeaturesEnabled: false,
            duoCliEnabled: false,
          },
        });
      });

      describe('when the setting changes', () => {
        it('updates autoModelRoutingEnabled', async () => {
          await findAiCommonSettings().vm.$emit('submit', {
            duoCoreFeaturesEnabled: false,
            duoCliEnabled: true,
            minimumAccessLevelExecuteAsync: 30,
            minimumAccessLevelExecuteSync: 30,
            autoModelRoutingEnabled: false,
          });

          expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
            input: expect.objectContaining({ autoModelRoutingEnabled: false }),
          });
        });
      });

      describe('when the setting is unchanged', () => {
        it('omits autoModelRoutingEnabled', async () => {
          await findAiCommonSettings().vm.$emit('submit', { duoCoreFeaturesEnabled: true });

          const [[{ input }]] = updateAiSettingsSuccessHandler.mock.calls;

          expect(input).not.toHaveProperty('autoModelRoutingEnabled');
        });
      });
    });

    describe('when the beta models setting has changed', () => {
      beforeEach(() => {
        axiosMock = new MockAdapter(axios);
        jest.spyOn(axios, 'post');

        createComponent({ provide: { betaSelfHostedModelsEnabled: true } });
      });

      afterEach(() => {
        axiosMock.restore();
      });

      it('triggers a post request to persist the change', async () => {
        await findAiModelsForm().vm.$emit('change', false);
        await findAiCommonSettings().vm.$emit('submit', {
          duoCoreFeaturesEnabled: false,
          minimumAccessLevelExecuteSync: 30,
          minimumAccessLevelExecuteAsync: 30,
        });
        await waitForPromises();

        expect(axios.post).toHaveBeenCalledWith(toggleBetaModelsPath);
      });

      it('keeps the loading state after the post request', async () => {
        axiosMock.onPost(toggleBetaModelsPath).reply(HTTP_STATUS_OK);
        await findAiModelsForm().vm.$emit('change', false);
        await findAiCommonSettings().vm.$emit('submit', {});
        await waitForPromises();

        expect(findAiCommonSettings().props('isSaving')).toBe(true);
      });
    });

    describe('while a save is pending', () => {
      beforeEach(async () => {
        updateApplicationSettings.mockReturnValueOnce(new Promise(() => {}));
        await findAiCommonSettings().vm.$emit('submit', {});
        await waitForPromises();
      });

      it('passes its loading state to AiCommonSettings', () => {
        expect(findAiCommonSettings().props('isSaving')).toBe(true);
      });

      it('ignores a second submit', async () => {
        await findAiCommonSettings().vm.$emit('submit', {});
        await waitForPromises();

        expect(updateApplicationSettings).toHaveBeenCalledTimes(1);
        expect(findAiCommonSettings().props('isSaving')).toBe(true);
      });
    });

    it('shows success message on successful update', async () => {
      updateApplicationSettings.mockResolvedValue();
      await findAiCommonSettings().vm.$emit('submit', {
        duoAvailability: AVAILABILITY_OPTIONS.DEFAULT_OFF,
        experimentFeaturesEnabled: false,
        duoCoreFeaturesEnabled: false,
        duoRemoteFlowsAvailability: false,
        duoFoundationalFlowsAvailability: false,
        minimumAccessLevelExecuteSync: 30,
        minimumAccessLevelExecuteAsync: 30,
      });
      await waitForPromises();
      expect(visitUrlWithAlerts).toHaveBeenCalledWith(
        expect.any(String),
        expect.arrayContaining([
          expect.objectContaining({
            message: 'Application settings saved successfully.',
          }),
        ]),
      );
    });

    it('keeps the loading state after a successful update', async () => {
      updateApplicationSettings.mockResolvedValue();
      await findAiCommonSettings().vm.$emit('submit', {});
      await waitForPromises();

      expect(findAiCommonSettings().props('isSaving')).toBe(true);
    });

    it('resets the loading state after a failed update', async () => {
      updateApplicationSettings.mockRejectedValue(new Error('Update failed'));
      await findAiCommonSettings().vm.$emit('submit', {});
      await waitForPromises();

      expect(findAiCommonSettings().props('isSaving')).toBe(false);
    });

    it('shows error message on failed update', async () => {
      const error = new Error('Update failed');
      updateApplicationSettings.mockRejectedValue(error);

      await findAiCommonSettings().vm.$emit('submit', {
        duoAvailability: AVAILABILITY_OPTIONS.DEFAULT_OFF,
        experimentFeaturesEnabled: false,
        duoCoreFeaturesEnabled: false,
        duoRemoteFlowsAvailability: false,
        duoFoundationalFlowsAvailability: false,
        minimumAccessLevelExecuteSync: 30,
        minimumAccessLevelExecuteAsync: 30,
      });

      await waitForPromises();

      expect(createAlert).toHaveBeenCalledWith(
        expect.objectContaining({
          message: error.message,
          error,
        }),
      );
    });
  });

  describe('DuoWorkflowFileAttachmentsForm', () => {
    describe.each([[true], [false]])(
      'when the dapWebChatFileAttachments flag is %p',
      (dapWebChatFileAttachments) => {
        beforeEach(async () => {
          await createComponent({ provide: { glFeatures: { dapWebChatFileAttachments } } });
        });

        it('renders only if enabled', () => {
          expect(findDuoWorkflowFileAttachmentsForm().exists()).toBe(dapWebChatFileAttachments);
        });
      },
    );

    it('initializes the checkbox from the injected value', async () => {
      await createComponent({
        provide: {
          ...duoWorkflowFileAttachmentsOnProvide,
          initialDuoWorkflowFileAttachmentsEnabled: true,
        },
      });

      expect(findDuoWorkflowFileAttachmentsForm().props('duoWorkflowFileAttachmentsEnabled')).toBe(
        true,
      );
    });

    describe('when GitLab Duo is never on', () => {
      beforeEach(async () => {
        await createComponent({
          provide: {
            ...duoWorkflowFileAttachmentsOnProvide,
            duoAvailability: AVAILABILITY_OPTIONS.NEVER_ON,
          },
        });
      });

      it('disables the checkbox', () => {
        expect(findDuoWorkflowFileAttachmentsForm().props('disabledCheckbox')).toBe(true);
      });
    });

    describe('when the setting is changed', () => {
      beforeEach(async () => {
        await createComponent({ provide: duoWorkflowFileAttachmentsOnProvide });

        findDuoWorkflowFileAttachmentsForm().vm.$emit('change', true);
        await nextTick();
      });

      it('marks the form as changed', () => {
        expect(findAiCommonSettings().props('hasParentFormChanged')).toBe(true);
      });

      it('sends duo_workflow_file_attachments_enabled to updateApplicationSettings', async () => {
        updateApplicationSettings.mockResolvedValue();
        await findAiCommonSettings().vm.$emit('submit', {});
        await waitForPromises();

        expect(updateApplicationSettings).toHaveBeenCalledWith(
          expect.objectContaining({ duo_workflow_file_attachments_enabled: true }),
        );
      });
    });

    describe('when it is unchanged', () => {
      beforeEach(async () => {
        await createComponent({ provide: duoWorkflowFileAttachmentsOnProvide });
        updateApplicationSettings.mockResolvedValue();
      });

      it('omits duo_workflow_file_attachments_enabled', async () => {
        await findAiCommonSettings().vm.$emit('submit', {});
        await waitForPromises();

        const [payload] = updateApplicationSettings.mock.calls.at(-1);

        expect(payload).not.toHaveProperty('duo_workflow_file_attachments_enabled');
      });
    });
  });

  describe('when duoProVisible', () => {
    it('is availabile it does display the connection form', () => {
      createComponent({ props: { duoProVisible: true } });
      expect(findCodeSuggestionsConnectionForm().exists()).toBe(true);
    });

    it('is not availabile it does not display the connection form', () => {
      createComponent({ props: { duoProVisible: false } });
      expect(findCodeSuggestionsConnectionForm().exists()).toBe(false);
    });
  });

  describe('canUpdateSelfHostedModelSettings', () => {
    describe('when canUpdateSelfHostedModelSettings is true', () => {
      it('renders AI models form', () => {
        expect(findAiModelsForm().exists()).toBe(true);
      });

      it('renders AI gateway URL input form', () => {
        expect(findAiGatewayUrlInputForm().exists()).toBe(true);
      });

      describe('when exposeDuoAgentPlatformServiceUrl is false', () => {
        it('does not render Duo Agent Platform Service URL input form', () => {
          expect(findDuoAgentPlatformServiceUrlInputForm().exists()).toBe(false);
        });
      });

      describe('when exposeDuoAgentPlatformServiceUrl is true', () => {
        it('renders Duo Agent Platform Service URL input form', () => {
          createComponent({
            provide: { exposeDuoAgentPlatformServiceUrl: true },
          });

          expect(findDuoAgentPlatformServiceUrlInputForm().exists()).toBe(true);
        });
      });

      it('renders the expanded logging form', () => {
        expect(findDuoExpandedLoggingForm().exists()).toBe(true);
      });
    });

    describe('NetworkAccessSettings', () => {
      it('renders NetworkAccessSettings', () => {
        expect(findNetworkAccessSettings().exists()).toBe(true);
      });
    });

    describe('ExecutionEnvironmentSandboxForm', () => {
      it('renders with the current setting', () => {
        expect(findExecutionEnvironmentSandboxForm().props('requireSandbox')).toBe(false);
      });

      describe('when it changes', () => {
        it('sends requireSandbox in the mutation', async () => {
          findExecutionEnvironmentSandboxForm().vm.$emit('change', true);
          await nextTick();

          await findAiCommonSettings().vm.$emit('submit', {});
          await waitForPromises();

          expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
            input: expect.objectContaining({ requireSandbox: true }),
          });
        });
      });

      describe('when it is unchanged', () => {
        it('omits requireSandbox from the mutation', async () => {
          await findAiCommonSettings().vm.$emit('submit', { minimumAccessLevelExecuteAsync: 50 });
          await waitForPromises();

          const [{ input }] = updateAiSettingsSuccessHandler.mock.calls.at(-1);

          expect(input).not.toHaveProperty('requireSandbox');
        });
      });
    });

    describe('DuoWebSearchForm', () => {
      it('renders as an instance-level setting with the current value', () => {
        expect(findDuoWebSearchForm().props()).toMatchObject({
          webSearchEnabled: false,
          instanceLevel: true,
        });
      });

      describe('when it changes', () => {
        it('sends webSearchEnabled in the mutation', async () => {
          findDuoWebSearchForm().vm.$emit('change', true);
          await nextTick();

          await findAiCommonSettings().vm.$emit('submit', {});
          await waitForPromises();

          expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
            input: expect.objectContaining({ webSearchEnabled: true }),
          });
        });
      });

      describe('when an admin turns it off', () => {
        beforeEach(async () => {
          await createComponent({
            provide: { initialWebSearchEnabled: true },
          });
        });

        it('sends webSearchEnabled as false', async () => {
          findDuoWebSearchForm().vm.$emit('change', false);
          await nextTick();

          await findAiCommonSettings().vm.$emit('submit', {});
          await waitForPromises();

          const [{ input }] = updateAiSettingsSuccessHandler.mock.calls.at(-1);

          expect(input.webSearchEnabled).toBe(false);
        });
      });

      describe('when it is unchanged', () => {
        it('omits webSearchEnabled from the mutation', async () => {
          await findAiCommonSettings().vm.$emit('submit', { minimumAccessLevelExecuteAsync: 50 });
          await waitForPromises();

          const [{ input }] = updateAiSettingsSuccessHandler.mock.calls.at(-1);

          expect(input).not.toHaveProperty('webSearchEnabled');
        });
      });
    });

    describe('DuoProjectMemoryForm', () => {
      describe('when duoProjectMemoryAvailable is false', () => {
        it('does not render the form', () => {
          expect(findDuoProjectMemoryForm().exists()).toBe(false);
        });
      });

      describe('when duoProjectMemoryAvailable is true', () => {
        beforeEach(async () => {
          await createComponent({ provide: { duoProjectMemoryAvailable: true } });
        });

        it('renders as an instance-level setting with the current value', () => {
          expect(findDuoProjectMemoryForm().props()).toMatchObject({
            duoProjectMemoryEnabled: false,
            instanceLevel: true,
          });
        });

        describe('when it changes', () => {
          it('sends duoProjectMemoryEnabled in the mutation', async () => {
            findDuoProjectMemoryForm().vm.$emit('change', true);
            await nextTick();

            await findAiCommonSettings().vm.$emit('submit', {});
            await waitForPromises();

            expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
              input: expect.objectContaining({ duoProjectMemoryEnabled: true }),
            });
          });
        });

        describe('when an admin turns it off', () => {
          beforeEach(async () => {
            await createComponent({
              provide: { duoProjectMemoryAvailable: true, initialDuoProjectMemoryEnabled: true },
            });
          });

          it('sends duoProjectMemoryEnabled as false', async () => {
            findDuoProjectMemoryForm().vm.$emit('change', false);
            await nextTick();

            await findAiCommonSettings().vm.$emit('submit', {});
            await waitForPromises();

            const [{ input }] = updateAiSettingsSuccessHandler.mock.calls.at(-1);

            expect(input.duoProjectMemoryEnabled).toBe(false);
          });
        });

        describe('when it is unchanged', () => {
          it('omits duoProjectMemoryEnabled from the mutation', async () => {
            await findAiCommonSettings().vm.$emit('submit', { minimumAccessLevelExecuteAsync: 50 });
            await waitForPromises();

            const [{ input }] = updateAiSettingsSuccessHandler.mock.calls.at(-1);

            expect(input).not.toHaveProperty('duoProjectMemoryEnabled');
          });
        });
      });
    });

    describe('when canConfigureAiLogging is false', () => {
      beforeEach(() => {
        createComponent({ provide: { canConfigureAiLogging: false } });
      });

      it('does not render the expanded logging form', () => {
        expect(findDuoExpandedLoggingForm().exists()).toBe(false);
      });
    });

    describe('when canUpdateSelfHostedModelSettings is false', () => {
      beforeEach(() => {
        createComponent({ provide: { canUpdateSelfHostedModelSettings: false } });
      });

      it('does not render self-hosted models form', () => {
        expect(findAiModelsForm().exists()).toBe(false);
      });

      it('does not render AI gateway URL input form', () => {
        expect(findAiGatewayUrlInputForm().exists()).toBe(false);
      });

      it('does not render Duo Agent Platform Service URL input form', () => {
        expect(findDuoAgentPlatformServiceUrlInputForm().exists()).toBe(false);
      });
    });
  });

  describe('canManageAigwTimeout', () => {
    describe('when canManageAigwTimeout is true', () => {
      it('renders the AI gateway timeout input form', () => {
        expect(findAiGatewayTimeoutInputForm().exists()).toBe(true);
      });
    });

    describe('when canManageAigwTimeout is false', () => {
      beforeEach(() => {
        createComponent({ provide: { canManageAigwTimeout: false } });
      });

      it('does not render the AI gateway timeout input form', () => {
        expect(findAiGatewayTimeoutInputForm().exists()).toBe(false);
      });
    });

    describe('when canUpdateSelfHostedModelSettings is false but canManageAigwTimeout is true', () => {
      beforeEach(() => {
        createComponent({
          provide: { canUpdateSelfHostedModelSettings: false, canManageAigwTimeout: true },
        });
      });

      it('renders the AI gateway timeout input form', () => {
        expect(findAiGatewayTimeoutInputForm().exists()).toBe(true);
      });

      it('does not render self-hosted models form', () => {
        expect(findAiModelsForm().exists()).toBe(false);
      });
    });
  });

  describe('Missing self-hosted models alert', () => {
    // The alert reflects that no self-hosted endpoint is configured yet, so it
    // is triggered identically by EITHER the AI Gateway URL or the Duo Agent
    // Platform service URL. This handler starts with both saved URLs empty.
    const emptyUrlsHandler = jest.fn().mockResolvedValue({
      data: {
        duoSettings: {
          aiGatewayUrl: '',
          aiGatewayTimeoutSeconds,
          duoCoreFeaturesEnabled: false,
          duoCliEnabled: true,
          duoAgentPlatformServiceUrl: '',
          selfHostedDuoAgentPlatformServiceSecure,
        },
      },
    });

    const createWithEmptyUrls = (provide = {}) =>
      createComponent({
        provide: {
          showGitlabManagedModelAlert: true,
          exposeDuoAgentPlatformServiceUrl: true,
          ...provide,
        },
        apolloHandlers: [
          [getDuoSettingsQuery, emptyUrlsHandler],
          [updateAiSettingsMutation, updateAiSettingsSuccessHandler],
        ],
      });

    // Both URL inputs gate the alert the same way. Each case proves the alert
    // responds independently to whichever input the admin edits.
    describe.each`
      inputName                           | findInput                                  | enteredValue
      ${'AI Gateway URL'}                 | ${findAiGatewayUrlInputForm}               | ${'http://localhost:5052'}
      ${'Duo Agent Platform service URL'} | ${findDuoAgentPlatformServiceUrlInputForm} | ${'localhost:50052'}
    `('when triggered via the $inputName', ({ findInput, enteredValue }) => {
      describe('when the saved URL is empty and no URL is entered', () => {
        beforeEach(async () => {
          await createWithEmptyUrls();
        });

        it('does not render', () => {
          expect(findMissingSelfHostedModelsAlert().exists()).toBe(false);
        });
      });

      describe('when the saved URL was empty and a URL is entered', () => {
        beforeEach(async () => {
          await createWithEmptyUrls();
        });

        it('renders', async () => {
          expect(findMissingSelfHostedModelsAlert().exists()).toBe(false);

          await findInput().vm.$emit('change', enteredValue);
          await nextTick();

          expect(findMissingSelfHostedModelsAlert().exists()).toBe(true);
          expect(findMissingSelfHostedModelsAlert().props('modelSelectionPath')).toBe(
            '/admin/gitlab_duo/model_selection',
          );
        });
      });

      describe('when the entered URL is cleared', () => {
        beforeEach(async () => {
          await createWithEmptyUrls();
        });

        it('hides again', async () => {
          await findInput().vm.$emit('change', enteredValue);
          await nextTick();
          expect(findMissingSelfHostedModelsAlert().exists()).toBe(true);

          await findInput().vm.$emit('change', '');
          await nextTick();
          expect(findMissingSelfHostedModelsAlert().exists()).toBe(false);
        });
      });
    });

    describe('when showGitlabManagedModelAlert is false', () => {
      beforeEach(async () => {
        await createWithEmptyUrls({ showGitlabManagedModelAlert: false });
      });

      it('does not render', async () => {
        await findAiGatewayUrlInputForm().vm.$emit('change', 'http://localhost:5052');
        await nextTick();

        expect(findMissingSelfHostedModelsAlert().exists()).toBe(false);
      });
    });

    describe('when the URLs are already saved', () => {
      beforeEach(async () => {
        // Default handler returns non-empty saved URLs.
        await createComponent({ provide: { showGitlabManagedModelAlert: true } });
      });

      it('does not render', () => {
        expect(findMissingSelfHostedModelsAlert().exists()).toBe(false);
      });
    });

    describe('when self-hosted models cannot be managed', () => {
      beforeEach(async () => {
        await createWithEmptyUrls({ canUpdateSelfHostedModelSettings: false });
      });

      it('does not render', () => {
        expect(findAiGatewayUrlInputForm().exists()).toBe(false);
        expect(findMissingSelfHostedModelsAlert().exists()).toBe(false);
      });
    });

    // never_on is the only availability that suppresses the alert. The others
    // render it (default_off included, since Duo can be turned on downstream).
    describe.each`
      availability                        | shouldRender
      ${AVAILABILITY_OPTIONS.NEVER_ON}    | ${false}
      ${AVAILABILITY_OPTIONS.DEFAULT_OFF} | ${true}
      ${AVAILABILITY_OPTIONS.DEFAULT_ON}  | ${true}
      ${AVAILABILITY_OPTIONS.ALWAYS_ON}   | ${true}
    `('when availability is $availability', ({ availability, shouldRender }) => {
      it(`${shouldRender ? 'renders' : 'does not render'} once a URL is entered`, async () => {
        await createWithEmptyUrls({ duoAvailability: availability });

        await findAiGatewayUrlInputForm().vm.$emit('change', 'http://localhost:5052');
        await nextTick();

        expect(findMissingSelfHostedModelsAlert().exists()).toBe(shouldRender);
      });
    });

    describe('when availability is changed to never_on', () => {
      beforeEach(async () => {
        await createWithEmptyUrls();
      });

      it('hides', async () => {
        await findAiGatewayUrlInputForm().vm.$emit('change', 'http://localhost:5052');
        await nextTick();
        expect(findMissingSelfHostedModelsAlert().exists()).toBe(true);

        await findAiCommonSettings().vm.$emit('radio-changed', AVAILABILITY_OPTIONS.NEVER_ON);
        await nextTick();
        expect(findMissingSelfHostedModelsAlert().exists()).toBe(false);
      });
    });
  });

  describe('onConnectionFormChange', () => {
    beforeEach(async () => {
      await createComponent({ props: { duoProVisible: true } });
    });

    describe('when event emitted', () => {
      it('sets hasParentFormChanged to true', async () => {
        await findCodeSuggestionsConnectionForm().vm.$emit('change', true);
        expect(findAiCommonSettings().props('hasParentFormChanged')).toBe(true);
      });

      it('sets hasParentFormChanged to false', async () => {
        await findCodeSuggestionsConnectionForm().vm.$emit('change', false);
        expect(findAiCommonSettings().props('hasParentFormChanged')).toBe(false);
      });
    });
  });

  describe('onAiModelsFormChange', () => {
    beforeEach(async () => {
      await createComponent();
    });

    describe('when ai models form changes', () => {
      it('updates hasParentFormChanged', async () => {
        await findAiModelsForm().vm.$emit('change', true);

        expect(findAiCommonSettings().props('hasParentFormChanged')).toBe(true);
      });
    });
  });

  describe('onAiGatewayUrlChange', () => {
    beforeEach(async () => {
      await createComponent();
    });

    describe('when the AI gateway url value changes', () => {
      it('updates hasParentFormChanged', async () => {
        await findAiGatewayUrlInputForm().vm.$emit('change', 'http://new-ai-gateway-url.com');

        expect(findAiCommonSettings().props('hasParentFormChanged')).toBe(true);
      });
    });
  });

  describe('onAiGatewayTimeoutChange', () => {
    beforeEach(async () => {
      await createComponent({ provide: { canUpdateSelfHostedModelSettings: true } });
    });

    it('passes the correct initial value to the timeout form', () => {
      expect(findAiGatewayTimeoutInputForm().props('value')).toBe(aiGatewayTimeoutSeconds);
    });

    describe('when the AI gateway timeout value changes', () => {
      it('updates hasParentFormChanged', async () => {
        await findAiGatewayTimeoutInputForm().vm.$emit('change', 300);

        expect(findAiCommonSettings().props('hasParentFormChanged')).toBe(true);
      });
    });
  });

  describe('onDuoAgentPlatformServiceUrlChange', () => {
    beforeEach(async () => {
      await createComponent({ provide: { exposeDuoAgentPlatformServiceUrl: true } });
    });

    describe('when the Duo Agent Platform Service URL value changes', () => {
      it('updates hasParentFormChanged', async () => {
        await findDuoAgentPlatformServiceUrlInputForm().vm.$emit('change', 'new-url:50052');

        expect(findAiCommonSettings().props('hasParentFormChanged')).toBe(true);
      });
    });
  });

  describe('onSelfHostedDuoAgentPlatformServiceSecureChange', () => {
    beforeEach(async () => {
      await createComponent({ provide: { exposeDuoAgentPlatformServiceUrl: true } });
    });

    describe('when secure checkbox value changes', () => {
      it('updates hasParentFormChanged', async () => {
        await findDuoAgentPlatformSecurityForm().vm.$emit('secure-change', true);

        expect(findAiCommonSettings().props('hasParentFormChanged')).toBe(true);
      });
    });
  });

  describe('onExpandedLoggingFormChanged', () => {
    beforeEach(async () => {
      await createComponent();
    });

    describe('when Duo expanded logging form changes', () => {
      it('updates hasParentFormChanged', async () => {
        await findDuoExpandedLoggingForm().vm.$emit('change', true);

        expect(findAiCommonSettings().props('hasParentFormChanged')).toBe(true);
      });
    });
  });

  describe('DuoAuditEventStreamingForm', () => {
    const submitSettings = async () => {
      await findAiCommonSettings().vm.$emit('submit', {});
      await waitForPromises();
    };

    beforeEach(() => {
      updateApplicationSettings.mockResolvedValue();
    });

    describe('when showAiAuditEventsStreamingSetting is true', () => {
      beforeEach(async () => {
        await createComponent();
        await findDuoAuditEventStreamingForm().vm.$emit('change', true);
      });

      it('renders the form', () => {
        expect(findDuoAuditEventStreamingForm().exists()).toBe(true);
      });

      it('sends the new value on save', async () => {
        await submitSettings();

        expect(updateApplicationSettings).toHaveBeenCalledWith(
          expect.objectContaining({ ai_audit_events_streaming_enabled: true }),
        );
      });
    });

    describe('when showAiAuditEventsStreamingSetting is false', () => {
      beforeEach(async () => {
        await createComponent({ provide: { showAiAuditEventsStreamingSetting: false } });
      });

      it('does not render the form', () => {
        expect(findDuoAuditEventStreamingForm().exists()).toBe(false);
      });

      it('does not send the setting on save', async () => {
        await submitSettings();

        expect(updateApplicationSettings).toHaveBeenCalledTimes(1);
        expect(updateApplicationSettings.mock.calls[0][0]).not.toHaveProperty(
          'ai_audit_events_streaming_enabled',
        );
      });
    });
  });

  describe('onTokenUsageTrackingChange', () => {
    const submitSettings = async () => {
      await findAiCommonSettings().vm.$emit('submit', {});
      await waitForPromises();
    };

    beforeEach(async () => {
      updateApplicationSettings.mockResolvedValue();
      await createComponent({ provide: { duoTokenUsageTrackingEnabled: false } });
    });

    it('does not mark the form as changed', () => {
      expect(findAiCommonSettings().props('hasParentFormChanged')).toBe(false);
    });

    it('sends the stored value on save', async () => {
      await submitSettings();

      expect(updateApplicationSettings).toHaveBeenCalledWith(
        expect.objectContaining({ duo_token_usage_tracking_enabled: false }),
      );
    });

    describe('when the token usage tracking form changes', () => {
      beforeEach(async () => {
        await findDuoTokenUsageTrackingForm().vm.$emit('change', true);
      });

      it('marks the form as changed', () => {
        expect(findAiCommonSettings().props('hasParentFormChanged')).toBe(true);
      });

      it('sends the new value on save', async () => {
        await submitSettings();

        expect(updateApplicationSettings).toHaveBeenCalledWith(
          expect.objectContaining({ duo_token_usage_tracking_enabled: true }),
        );
      });
    });

    describe('when GitLab Duo is never on', () => {
      beforeEach(async () => {
        await findAiCommonSettings().vm.$emit('radio-changed', AVAILABILITY_OPTIONS.NEVER_ON);
      });

      it('disables the token usage tracking form', () => {
        expect(findDuoTokenUsageTrackingForm().props('disabledCheckbox')).toBe(true);
      });
    });
  });

  describe('onDuoChatHistoryExpirationFormChanged', () => {
    beforeEach(async () => {
      await createComponent();
    });

    it('renders the DuoChatHistoryExpirationForm component', () => {
      expect(findDuoChatHistoryExpirationForm().exists()).toBe(true);
    });

    describe('when days value changes', () => {
      it('updates chatExpirationDays', async () => {
        await findDuoChatHistoryExpirationForm().vm.$emit('change-expiration-days', 15);

        expect(findAiCommonSettings().props('hasParentFormChanged')).toBe(true);
      });
    });

    describe('when column value changes', () => {
      it('updates chatExpirationColumn', async () => {
        await findDuoChatHistoryExpirationForm().vm.$emit('change-expiration-column', 'created_at');

        expect(findAiCommonSettings().props('hasParentFormChanged')).toBe(true);
      });
    });

    describe('when the default expiration values are provided', () => {
      it('does not update hasParentFormChanged', async () => {
        await findDuoChatHistoryExpirationForm().vm.$emit('change-expiration-days', 30);
        await findDuoChatHistoryExpirationForm().vm.$emit(
          'change-expiration-column',
          'last_updated_at',
        );

        expect(findAiCommonSettings().props('hasParentFormChanged')).toBe(false);
      });
    });
  });

  describe('minimum access level permissions integration', () => {
    it('calls mutation with new minimumAccessLevelExecuteAsync value', async () => {
      await createComponent({
        provide: { initialMinimumAccessLevelExecuteAsync: 30 },
      });

      await findAiCommonSettings().vm.$emit('submit', {
        minimumAccessLevelExecuteAsync: 50,
      });

      expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
        input: expect.objectContaining({
          minimumAccessLevelExecuteAsync: 'OWNER',
        }),
      });
    });

    describe('when both change', () => {
      beforeEach(async () => {
        await createComponent();
      });

      it('calls mutation with both values', async () => {
        await findAiCommonSettings().vm.$emit('submit', {
          minimumAccessLevelExecuteAsync: 50,
          minimumAccessLevelExecuteSync: 10,
        });

        expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
          input: expect.objectContaining({
            minimumAccessLevelExecute: 'GUEST',
            minimumAccessLevelExecuteAsync: 'OWNER',
          }),
        });
      });
    });

    describe('with "Everyone" support', () => {
      describe('when changing from role to Everyone', () => {
        beforeEach(async () => {
          await createComponent({
            provide: {
              initialMinimumAccessLevelExecuteAsync: 30,
              initialMinimumAccessLevelExecuteSync: 30,
            },
          });
        });

        it('maps -1 to null', async () => {
          await findAiCommonSettings().vm.$emit('submit', {
            minimumAccessLevelExecuteAsync: 40,
            minimumAccessLevelExecuteSync: -1,
          });

          expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
            input: expect.objectContaining({
              minimumAccessLevelExecute: null,
              minimumAccessLevelExecuteAsync: 'MAINTAINER',
            }),
          });
        });
      });

      describe('when changing from Everyone to role', () => {
        beforeEach(async () => {
          await createComponent({
            provide: {
              initialMinimumAccessLevelExecuteAsync: -1,
              initialMinimumAccessLevelExecuteSync: -1,
            },
          });
        });

        it('maps role to string', async () => {
          await findAiCommonSettings().vm.$emit('submit', {
            minimumAccessLevelExecuteAsync: 30,
            minimumAccessLevelExecuteSync: 30,
          });

          expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
            input: expect.objectContaining({
              minimumAccessLevelExecute: 'DEVELOPER',
              minimumAccessLevelExecuteAsync: 'DEVELOPER',
            }),
          });
        });
      });
    });

    describe('minimum access level conditional mutation', () => {
      beforeEach(() => {
        updateAiSettingsSuccessHandler.mockClear();
      });

      describe('when both change', () => {
        beforeEach(async () => {
          await createComponent();
        });

        it('calls mutation with both values', async () => {
          await findAiCommonSettings().vm.$emit('submit', {
            minimumAccessLevelExecuteAsync: 60,
            minimumAccessLevelExecuteSync: 50,
          });

          expect(updateAiSettingsSuccessHandler).toHaveBeenCalledWith({
            input: expect.objectContaining({
              minimumAccessLevelExecute: 'OWNER',
              minimumAccessLevelExecuteAsync: 'ADMIN',
            }),
          });
        });
      });

      describe('when unchanged', () => {
        it('excludes minimumAccessLevelExecuteAsync', async () => {
          await createComponent({
            provide: { initialMinimumAccessLevelExecuteSync: 30 },
          });

          await findAiCommonSettings().vm.$emit('submit', {
            minimumAccessLevelExecuteAsync: 30,
            minimumAccessLevelExecuteSync: 10,
          });

          const { input } = updateAiSettingsSuccessHandler.mock.calls[0][0];
          expect(input.minimumAccessLevelExecute).toBe('GUEST');
          expect(input.minimumAccessLevelExecuteAsync).toBeUndefined();
        });

        it('excludes minimumAccessLevelExecute', async () => {
          await createComponent({
            provide: { initialMinimumAccessLevelExecuteAsync: 30 },
          });

          await findAiCommonSettings().vm.$emit('submit', {
            minimumAccessLevelExecuteAsync: 50,
            minimumAccessLevelExecuteSync: 30,
          });

          const { input } = updateAiSettingsSuccessHandler.mock.calls[0][0];
          expect(input.minimumAccessLevelExecuteAsync).toBe('OWNER');
          expect(input.minimumAccessLevelExecute).toBeUndefined();
        });
      });

      describe('when neither has changed', () => {
        beforeEach(async () => {
          await createComponent();
        });

        it('excludes both fields', async () => {
          await findAiCommonSettings().vm.$emit('submit', {
            minimumAccessLevelExecuteAsync: 30,
            minimumAccessLevelExecuteSync: 30,
          });

          const { input } = updateAiSettingsSuccessHandler.mock.calls[0][0];
          expect(input.minimumAccessLevelExecute).toBeUndefined();
          expect(input.minimumAccessLevelExecuteAsync).toBeUndefined();
        });
      });
    });
  });
});
