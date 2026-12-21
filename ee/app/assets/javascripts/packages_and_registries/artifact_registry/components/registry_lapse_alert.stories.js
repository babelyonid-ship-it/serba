import createMockApollo from 'helpers/mock_apollo_helper';
import {
  ORGANIZATION_GID,
  mockArtifactRegistry,
  mockArtifactRegistryResponse,
} from 'ee_jest/packages_and_registries/artifact_registry/mock_data';
import getArtifactRegistrySuspensionQuery from '../graphql/queries/get_artifact_registry_suspension.query.graphql';
import RegistryLapseAlert from './registry_lapse_alert.vue';

export default {
  component: RegistryLapseAlert,
  title: 'ee/packages_and_registries/artifact_registry/components/registry_lapse_alert',
};

const Template = (_, { argTypes }) => ({
  components: { RegistryLapseAlert },
  props: Object.keys(argTypes),
  apolloProvider: createMockApollo([
    [
      getArtifactRegistrySuspensionQuery,
      () =>
        Promise.resolve(
          mockArtifactRegistryResponse(mockArtifactRegistry({ suspensionDate: '2026-12-21' })),
        ),
    ],
  ]),
  provide: { organizationGid: ORGANIZATION_GID },
  template: '<registry-lapse-alert v-bind="$props" />',
});

const defaultArgs = {
  canRenewSubscription: false,
  renewSubscriptionUrl: 'https://customers.gitlab.com/gitlab/namespaces/22/renew',
  docsUrl: 'https://docs.gitlab.com/artifact-central/#renew-your-subscription',
};

export const SelfManaged = Template.bind({});
SelfManaged.args = { ...defaultArgs, canRenewSubscription: true };

export const SelfManagedViewer = Template.bind({});
SelfManagedViewer.args = defaultArgs;

export const GitLabComBillingOwner = Template.bind({});
GitLabComBillingOwner.args = { ...defaultArgs, canRenewSubscription: true };

export const GitLabComViewer = Template.bind({});
GitLabComViewer.args = defaultArgs;
