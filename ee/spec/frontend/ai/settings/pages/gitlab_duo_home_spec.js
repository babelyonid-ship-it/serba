import { shallowMount } from '@vue/test-utils';
import FunctionalVerificationsCard from 'ee/ai/settings/components/functional_verifications/functional_verifications_card.vue';
import CodeSuggestionsUsage from 'ee/usage_quotas/code_suggestions/components/code_suggestions_usage.vue';
import HealthCheckList from 'ee/usage_quotas/code_suggestions/components/health_check_list.vue';
import DuoSeatUtilizationInfoCard from 'ee/ai/settings/components/duo_seat_utilization_info_card.vue';
import DuoModelsConfigurationInfoCard from 'ee/ai/settings/components/duo_models_configuration_info_card.vue';
import DuoAgentPlatformBuyCreditsCard from 'ee/ai/settings/components/duo_agent_platform_buy_credits_card.vue';
import DuoGovernanceInfoCard from 'ee/ai/settings/components/duo_governance_info_card.vue';
import GitlabDuoHome from 'ee/ai/settings/pages/gitlab_duo_home.vue';
import DuoUsageAnalyticsCard from 'ee/ai/settings/components/duo_usage_analytics_card.vue';
import SeedExternalAgents from 'ee/ai/settings/components/seed_external_agents.vue';
import { DUO_CORE, DUO_PRO, DUO_ENTERPRISE } from 'ee/constants/duo';
import { GITLAB_CREDITS } from 'ee/constants/billings';
import { stubComponent } from 'helpers/stub_component';

describe('GitLab Duo Home', () => {
  const defaultSlotProps = {
    totalValue: 100,
    usageValue: 50,
    activeDuoTier: DUO_PRO,
    addOnPurchases: [{ name: DUO_PRO }],
  };

  let wrapper;

  const createComponent = ({
    isSaaS = true,
    isAdminInstanceDuoHome = false,
    agenticChatVerificationCheckEnabled = false,
    canReadSelfHostedModels = false,
    canReadModelSelection = false,
    customSlotProps = {},
    duoInstanceModelSelectionPath = '/admin/gitlab_duo/model_selection',
    modelSwitchingEnabled = false,
    modelSwitchingPath = 'groups/test/-/settings/gitlab_duo/model_selection',
    gitlabCreditsDashboardPath = '',
  } = {}) => {
    wrapper = shallowMount(GitlabDuoHome, {
      provide: {
        isSaaS,
        isAdminInstanceDuoHome,
        agenticChatVerificationCheckEnabled,
        canReadSelfHostedModels,
        duoInstanceModelSelectionPath,
        modelSwitchingEnabled,
        modelSwitchingPath,
        canReadModelSelection,
        gitlabCreditsDashboardPath,
      },
      stubs: {
        CodeSuggestionsUsage: stubComponent(CodeSuggestionsUsage, {
          template: `
            <div>
              <slot name="health-check"></slot>
              <slot name="duo-card" v-bind="$options.slotProps"></slot>
            </div>
          `,
          slotProps: {
            ...defaultSlotProps,
            ...customSlotProps,
          },
        }),
      },
    });
  };

  const findCodeSuggestionsUsage = () => wrapper.findComponent(CodeSuggestionsUsage);
  const findHealthCheckList = () => wrapper.findComponent(HealthCheckList);
  const findFunctionalVerificationsCard = () => wrapper.findComponent(FunctionalVerificationsCard);
  const findDuoSeatUtilizationInfoCard = () => wrapper.findComponent(DuoSeatUtilizationInfoCard);
  const findDuoModelsConfigurationCard = () =>
    wrapper.findComponent(DuoModelsConfigurationInfoCard);
  const findDuoAgentPlatformBuyCreditsCard = () =>
    wrapper.findComponent(DuoAgentPlatformBuyCreditsCard);
  const findDuoGovernanceInfoCard = () => wrapper.findComponent(DuoGovernanceInfoCard);
  const findSeedExternalAgents = () => wrapper.findComponent(SeedExternalAgents);

  describe('when SaaS', () => {
    describe('when its the admin instance Duo page', () => {
      it('renders the correct components', () => {
        createComponent({ isSaaS: true, isAdminInstanceDuoHome: true });

        expect(findCodeSuggestionsUsage().exists()).toBe(false);
        expect(findDuoSeatUtilizationInfoCard().exists()).toBe(false);
        expect(findDuoAgentPlatformBuyCreditsCard().exists()).toBe(false);
        expect(findDuoModelsConfigurationCard().exists()).toBe(false);
        expect(findHealthCheckList().exists()).toBe(false);
      });
    });

    describe('when its the group settings Duo page', () => {
      beforeEach(() => {
        createComponent({ isSaaS: true, isAdminInstanceDuoHome: false });
      });

      it('renders the correct base components', () => {
        expect(findCodeSuggestionsUsage().exists()).toBe(true);
        expect(findHealthCheckList().exists()).toBe(false);
      });

      it('does not render SeedExternalAgents', () => {
        expect(findSeedExternalAgents().exists()).toBe(false);
      });

      it('passes the correct props to `CodeSuggestionsUsage`', () => {
        expect(findCodeSuggestionsUsage().props()).toMatchObject({
          title: 'GitLab Duo',
          subtitle:
            'Monitor, manage, and customize AI-powered features to ensure efficient utilization and alignment.',
        });
      });

      describe('when modelSwitchingEnabled is true', () => {
        it('renders model switching card for model selection', () => {
          createComponent({
            isSaaS: true,
            isAdminInstanceDuoHome: false,
            modelSwitchingEnabled: true,
          });

          const modelSwitchingCard = findDuoModelsConfigurationCard();
          expect(modelSwitchingCard.props('duoModelsConfigurationProps')).toMatchObject({
            header: 'Model selection',
            description: 'Assign models to AI-native features.',
            buttonText: 'Manage models',
            path: 'groups/test/-/settings/gitlab_duo/model_selection',
          });
        });
      });

      describe('when modelSwitchingEnabled is false', () => {
        it('does not render model switching card', () => {
          createComponent({
            isSaaS: true,
            isAdminInstanceDuoHome: false,
            modelSwitchingEnabled: false,
          });

          expect(findDuoModelsConfigurationCard().exists()).toBe(false);
        });
      });
    });
  });

  describe('when self-managed', () => {
    describe('when admin instance Duo page', () => {
      beforeEach(() => {
        createComponent({ isSaaS: false, isAdminInstanceDuoHome: true });
      });

      it('renders the correct base components', () => {
        expect(findCodeSuggestionsUsage().exists()).toBe(true);
        expect(findHealthCheckList().exists()).toBe(true);
      });

      it('renders SeedExternalAgents', () => {
        expect(findSeedExternalAgents().exists()).toBe(true);
      });

      it('passes the correct props to `CodeSuggestionsUsage`', () => {
        expect(findCodeSuggestionsUsage().props()).toMatchObject({
          title: 'GitLab Duo',
          subtitle:
            'Monitor, manage, and customize AI-powered features to ensure efficient utilization and alignment.',
        });
      });
    });

    describe('model switching card', () => {
      describe('with Duo Self-Hosted', () => {
        describe('when `canReadSelfHostedModels` is true', () => {
          beforeEach(() => {
            createComponent({
              isSaaS: false,
              isAdminInstanceDuoHome: true,
              canReadSelfHostedModels: true,
            });
          });

          it('renders card', () => {
            const duoSelfHostedCard = findDuoModelsConfigurationCard();
            expect(duoSelfHostedCard.props('duoModelsConfigurationProps')).toMatchObject({
              header: 'GitLab Duo Self-Hosted',
              description: 'Assign self-hosted models to specific AI-native features.',
              buttonText: 'Configure GitLab Duo Self-Hosted',
              path: '/admin/gitlab_duo/model_selection',
            });
          });
        });

        describe('when `canReadSelfHostedModels` is false', () => {
          beforeEach(() => {
            createComponent({
              isSaaS: false,
              isAdminInstanceDuoHome: true,
              canReadSelfHostedModels: false,
            });
          });

          it('does not render card', () => {
            expect(findDuoModelsConfigurationCard().exists()).toBe(false);
          });
        });
      });

      describe('with instance-level model selection', () => {
        describe('when `canReadModelSelection` is true', () => {
          beforeEach(() => {
            createComponent({
              isSaaS: false,
              isAdminInstanceDuoHome: true,
              canReadModelSelection: true,
            });
          });

          it('renders the card', () => {
            const duoSelfHostedCard = findDuoModelsConfigurationCard();
            expect(duoSelfHostedCard.props('duoModelsConfigurationProps')).toMatchObject({
              header: 'Model selection',
              description:
                'Assign self-hosted or cloud-connected models to use with specific AI-native features.',
              buttonText: 'Manage models',
              path: '/admin/gitlab_duo/model_selection',
            });
          });
        });

        describe('when `canReadModelSelection` is false', () => {
          beforeEach(() => {
            createComponent({
              isSaaS: false,
              isAdminInstanceDuoHome: true,
              canReadModelSelection: false,
            });
          });

          it('does not render the card', () => {
            expect(findDuoModelsConfigurationCard().exists()).toBe(false);
          });
        });
      });

      describe('when `canReadModelSelection` and `canReadSelfHostedModels` are true', () => {
        beforeEach(() => {
          createComponent({
            isSaaS: false,
            isAdminInstanceDuoHome: true,
            canReadSelfHostedModels: true,
            canReadModelSelection: true,
          });
        });

        it('renders the card', () => {
          const duoSelfHostedCard = findDuoModelsConfigurationCard();
          expect(duoSelfHostedCard.props('duoModelsConfigurationProps')).toMatchObject({
            header: 'Model selection',
            description:
              'Assign self-hosted or cloud-connected models to use with specific AI-native features.',
            buttonText: 'Manage models',
            path: '/admin/gitlab_duo/model_selection',
          });
        });
      });
    });
  });

  it('renders DuoSeatUtilizationInfoCard with correct props', () => {
    createComponent();

    expect(findDuoSeatUtilizationInfoCard().exists()).toBe(true);
    expect(findDuoSeatUtilizationInfoCard().props()).toMatchObject(defaultSlotProps);
  });

  describe('functional verifications card', () => {
    describe('when self-managed, on the admin page, and the check is enabled', () => {
      beforeEach(() => {
        createComponent({
          isSaaS: false,
          isAdminInstanceDuoHome: true,
          agenticChatVerificationCheckEnabled: true,
        });
      });

      it('is rendered', () => {
        expect(findFunctionalVerificationsCard().exists()).toBe(true);
      });
    });

    describe('when the check is disabled', () => {
      beforeEach(() => {
        createComponent({
          isSaaS: false,
          isAdminInstanceDuoHome: true,
          agenticChatVerificationCheckEnabled: false,
        });
      });

      it('is not rendered', () => {
        expect(findFunctionalVerificationsCard().exists()).toBe(false);
      });
    });

    describe('when not on the admin page', () => {
      beforeEach(() => {
        createComponent({
          isSaaS: false,
          isAdminInstanceDuoHome: false,
          agenticChatVerificationCheckEnabled: true,
        });
      });

      it('is not rendered', () => {
        expect(findFunctionalVerificationsCard().exists()).toBe(false);
      });
    });

    it('is not rendered on SaaS', () => {
      createComponent({
        isSaaS: true,
        isAdminInstanceDuoHome: true,
        agenticChatVerificationCheckEnabled: true,
      });

      expect(findFunctionalVerificationsCard().exists()).toBe(false);
    });
  });

  describe('duo usage analytics card', () => {
    const findDuoUsageAnalyticsCard = () => wrapper.findComponent(DuoUsageAnalyticsCard);

    describe('when gitlabCreditsDashboardPath is provided', () => {
      beforeEach(() => {
        createComponent({ gitlabCreditsDashboardPath: '/due-usage-url' });
      });

      it('is rendered', () => {
        expect(findDuoUsageAnalyticsCard().exists()).toBe(true);
      });
    });

    describe('when gitlabCreditsDashboardPath is absent', () => {
      beforeEach(() => {
        createComponent({ gitlabCreditsDashboardPath: null });
      });

      it('is not rendered', () => {
        expect(wrapper.findComponent(DuoUsageAnalyticsCard).exists()).toBe(false);
      });
    });
  });

  describe('duo governance info card', () => {
    describe('when not on admin page', () => {
      beforeEach(() => {
        createComponent({ isAdminInstanceDuoHome: false });
      });

      it('is rendered', () => {
        expect(findDuoGovernanceInfoCard().exists()).toBe(true);
      });
    });

    describe('when on the admin page', () => {
      beforeEach(() => {
        createComponent({ isAdminInstanceDuoHome: true });
      });

      it('is not rendered', () => {
        expect(findDuoGovernanceInfoCard().exists()).toBe(false);
      });
    });
  });

  describe('template rendering', () => {
    it('renders the correct cards for Duo Pro', () => {
      createComponent({ customSlotProps: { activeDuoTier: DUO_PRO } });

      expect(findDuoAgentPlatformBuyCreditsCard().exists()).toBe(false);
      expect(findDuoSeatUtilizationInfoCard().exists()).toBe(true);
    });

    it('renders the correct cards for Duo Enterprise', () => {
      createComponent({ customSlotProps: { activeDuoTier: DUO_ENTERPRISE } });

      expect(findDuoAgentPlatformBuyCreditsCard().exists()).toBe(false);
      expect(findDuoSeatUtilizationInfoCard().exists()).toBe(true);
    });

    it('renders the DuoAgentPlatformBuyCreditsCard for Duo Core', () => {
      createComponent({ customSlotProps: { activeDuoTier: DUO_CORE } });

      expect(findDuoAgentPlatformBuyCreditsCard().exists()).toBe(true);
      expect(findDuoAgentPlatformBuyCreditsCard().props('hasGitlabCredits')).toBe(false);
      expect(findDuoSeatUtilizationInfoCard().exists()).toBe(false);
    });

    it('renders the DuoAgentPlatformBuyCreditsCard for GitLab Credits', () => {
      createComponent({
        customSlotProps: { activeDuoTier: DUO_CORE, addOnPurchases: [{ name: GITLAB_CREDITS }] },
      });

      expect(findDuoAgentPlatformBuyCreditsCard().exists()).toBe(true);
      expect(findDuoAgentPlatformBuyCreditsCard().props('hasGitlabCredits')).toBe(true);
      expect(findDuoSeatUtilizationInfoCard().exists()).toBe(false);
    });
  });
});
