import VueApollo from 'vue-apollo';
import {
  mockCreditCapsData,
  mockCreditCapsDataDisabled,
  mockCreditCapsNullCap,
  mockCreditCapsBudgetCapsNull,
  mockCreditCapsDataZeroCap,
  mockCreditCapsDataWithDailyCap,
  mockCreditCapsDataDailyOnly,
  mockUpsertFlatUserCapSuccess,
  mockUpsertDailyCapSuccess,
  mockUpsertFlatUserCapErrors,
  mockUserOverridesData,
  mockUserOverridesEmpty,
  mockUserOverridesPage1of2,
  mockUserOverridesPage2of2,
  mockUserOverridesWithDailyData,
  mockUpsertUserOverridesSuccess,
  mockUpsertUserOverridesWithDailySuccess,
  mockUpsertUserOverridesErrors,
  mockSearchAllUsersResult,
  mockSearchGroupUsersResult,
  mockSpendProfilesData,
  mockSpendProfilesEmpty,
  mockCreateSpendProfileSuccess,
  mockCreateSpendProfileErrors,
} from 'ee_jest/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/mock_data';
import { createMockClient } from 'helpers/mock_apollo_helper';
import searchAllUsersQuery from '~/graphql_shared/queries/users_search_all.query.graphql';
import searchGroupUsersQuery from '~/graphql_shared/queries/group_users_search.query.graphql';
import getCreditCapsQuery from '../graphql/get_credit_caps.query.graphql';
import upsertFlatUserCapMutation from '../graphql/upsert_flat_user_cap.mutation.graphql';
import getUserOverridesQuery from '../graphql/get_user_overrides.query.graphql';
import upsertUserOverridesMutation from '../graphql/upsert_user_overrides.mutation.graphql';
import getSpendProfilesQuery from '../graphql/get_spend_profiles.query.graphql';
import createSpendProfileMutation from '../graphql/create_spend_profile.mutation.graphql';
import CreditCapsDashboardApp from './app.vue';

// GlModal renders in a portal outside canvasElement, so document.querySelector
// is used throughout instead of canvasElement.querySelector.
const waitForElement = async (selector, { until = () => true, timeout = 5000 } = {}) => {
  const deadline = Date.now() + timeout;
  let element = document.querySelector(selector);
  while (!element || !until(element)) {
    if (Date.now() >= deadline) throw new Error(`Timed out waiting for ${selector}`);
    // eslint-disable-next-line no-await-in-loop
    await new Promise((resolve) => {
      setTimeout(resolve, 50);
    });
    element = document.querySelector(selector);
  }
  return element;
};

const openAndSubmitCreateModal = async () => {
  const newButton = await waitForElement('[data-testid="new-spend-profile-button"]');
  newButton.click();

  const nameInput = await waitForElement('[data-testid="create-spend-profile-name-input"]');
  nameInput.value = 'My profile';
  nameInput.dispatchEvent(new Event('input'));

  const submitButton = await waitForElement('[data-testid="create-spend-profile-submit-button"]', {
    until: (button) => !button.disabled,
  });
  submitButton.click();
};

const meta = {
  title: 'ee/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/components/app',
  component: CreditCapsDashboardApp,
};

export default meta;

const createTemplate = ({
  queryHandler,
  mutationHandler,
  overridesHandler,
  overridesSaveHandler,
  searchAllUsersHandler,
  searchGroupUsersHandler,
  spendProfilesHandler,
  createSpendProfileHandler,
  namespacePath = null,
  dailyCap = false,
  spendProfiles = true,
} = {}) => {
  const defaultClient = createMockClient([
    [getCreditCapsQuery, queryHandler ?? (() => Promise.resolve(mockCreditCapsData))],
    [
      upsertFlatUserCapMutation,
      mutationHandler ?? (() => Promise.resolve(mockUpsertFlatUserCapSuccess)),
    ],
    [getUserOverridesQuery, overridesHandler ?? (() => Promise.resolve(mockUserOverridesData))],
    [
      upsertUserOverridesMutation,
      overridesSaveHandler ?? (() => Promise.resolve(mockUpsertUserOverridesSuccess)),
    ],
    [
      searchAllUsersQuery,
      searchAllUsersHandler ?? (() => Promise.resolve(mockSearchAllUsersResult)),
    ],
    [
      searchGroupUsersQuery,
      searchGroupUsersHandler ?? (() => Promise.resolve(mockSearchGroupUsersResult)),
    ],
    [getSpendProfilesQuery, spendProfilesHandler ?? (() => Promise.resolve(mockSpendProfilesData))],
    [
      createSpendProfileMutation,
      createSpendProfileHandler ?? (() => Promise.resolve(mockCreateSpendProfileSuccess)),
    ],
  ]);

  const apolloProvider = new VueApollo({ defaultClient });

  return (args, { argTypes }) => {
    // Set per render: stories are defined up front, so a per-story flag must not be set at definition.
    window.gon = {
      ...window.gon,
      features: {
        ...(window.gon?.features ?? {}),
        creditCapsBulkUpdate: true,
        creditCapsDailyCap: dailyCap,
        spendProfilesUi: spendProfiles,
      },
    };

    return {
      apolloProvider,
      components: { CreditCapsDashboardApp },
      provide: { namespacePath },
      props: Object.keys(argTypes),
      template: `<credit-caps-dashboard-app />`,
    };
  };
};

export const Default = {
  render: createTemplate(),
};

export const CapDisabled = {
  render: createTemplate({
    queryHandler: () => Promise.resolve(mockCreditCapsDataDisabled),
  }),
};

export const NullCap = {
  render: createTemplate({
    queryHandler: () => Promise.resolve(mockCreditCapsNullCap),
    overridesHandler: () => Promise.resolve(mockUserOverridesEmpty),
  }),
};

export const ZeroCapEnabled = {
  render: createTemplate({
    queryHandler: () => Promise.resolve(mockCreditCapsDataZeroCap),
  }),
};

export const GroupScoped = {
  render: createTemplate({ namespacePath: 'my-group' }),
};

export const OverridesEmpty = {
  render: createTemplate({
    overridesHandler: () => Promise.resolve(mockUserOverridesEmpty),
  }),
};

export const OverridesPaginated = {
  render: createTemplate({
    overridesHandler: (variables) => {
      if (variables.before) return Promise.resolve(mockUserOverridesPage1of2);
      if (variables.after) return Promise.resolve(mockUserOverridesPage2of2);
      return Promise.resolve(mockUserOverridesPage1of2);
    },
  }),
};

export const LoadingState = {
  render: createTemplate({
    queryHandler: () => new Promise(() => {}),
    overridesHandler: () => new Promise(() => {}),
  }),
};

export const ErrorState = {
  render: createTemplate({
    queryHandler: () => Promise.reject(new Error('Failed to fetch credit cap data')),
    overridesHandler: () => Promise.reject(new Error('Failed to fetch overrides')),
  }),
};

export const NullBudgetCaps = {
  render: createTemplate({
    queryHandler: () => Promise.resolve(mockCreditCapsBudgetCapsNull),
  }),
};

export const Saving = {
  render: createTemplate({
    mutationHandler: () => new Promise(() => {}),
    overridesSaveHandler: () => new Promise(() => {}),
  }),
};

export const SaveError = {
  render: createTemplate({
    mutationHandler: () => Promise.resolve(mockUpsertFlatUserCapErrors),
  }),
};

export const OverridesSaveError = {
  render: createTemplate({
    overridesSaveHandler: () => Promise.resolve(mockUpsertUserOverridesErrors),
  }),
};

export const AddOverrideModalSaaS = {
  render: createTemplate({
    namespacePath: 'my-group',
  }),
};

export const WithSearchError = {
  render: createTemplate({
    searchAllUsersHandler: () => Promise.reject(new Error('Failed to search for users')),
    searchGroupUsersHandler: () => Promise.reject(new Error('Failed to search for users')),
  }),
};

export const DailyCaps = {
  render: createTemplate({
    dailyCap: true,
    queryHandler: () => Promise.resolve(mockCreditCapsDataWithDailyCap),
    mutationHandler: () => Promise.resolve(mockUpsertDailyCapSuccess),
    overridesHandler: () => Promise.resolve(mockUserOverridesWithDailyData),
    overridesSaveHandler: () => Promise.resolve(mockUpsertUserOverridesWithDailySuccess),
  }),
};

export const DailyCapNotSet = {
  render: createTemplate({ dailyCap: true }),
};

export const DailyCapOnly = {
  render: createTemplate({
    dailyCap: true,
    queryHandler: () => Promise.resolve(mockCreditCapsDataDailyOnly),
    overridesHandler: () => Promise.resolve(mockUserOverridesWithDailyData),
    overridesSaveHandler: () => Promise.resolve(mockUpsertUserOverridesWithDailySuccess),
  }),
};

export const DailyCapNoFlatCaps = {
  render: createTemplate({
    dailyCap: true,
    queryHandler: () => Promise.resolve(mockCreditCapsNullCap),
    overridesHandler: () => Promise.resolve(mockUserOverridesEmpty),
  }),
};

export const SpendProfilesEmpty = {
  render: createTemplate({
    spendProfilesHandler: () => Promise.resolve(mockSpendProfilesEmpty),
  }),
};

export const SpendProfilesLoading = {
  render: createTemplate({
    spendProfilesHandler: () => new Promise(() => {}),
  }),
};

export const SpendProfilesError = {
  render: createTemplate({
    spendProfilesHandler: () => Promise.reject(new Error('Failed to fetch spend profiles')),
  }),
};

export const SpendProfilesCreateLoading = {
  render: createTemplate({
    createSpendProfileHandler: () => new Promise(() => {}),
  }),
  play: openAndSubmitCreateModal,
};

export const SpendProfilesCreateError = {
  render: createTemplate({
    createSpendProfileHandler: () => Promise.resolve(mockCreateSpendProfileErrors),
  }),
  play: openAndSubmitCreateModal,
};
