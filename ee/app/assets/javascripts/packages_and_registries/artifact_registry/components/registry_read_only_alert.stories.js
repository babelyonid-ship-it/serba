import RegistryReadOnlyAlert from './registry_read_only_alert.vue';

export default {
  component: RegistryReadOnlyAlert,
  title: 'ee/packages_and_registries/artifact_registry/components/registry_read_only_alert',
};

const Template = (_, { argTypes }) => ({
  components: { RegistryReadOnlyAlert },
  props: Object.keys(argTypes),
  template: '<registry-read-only-alert v-bind="$props" />',
});

const defaultArgs = {
  gitlabComSubscriptions: false,
  canRenewSubscription: false,
  subscriptionsUrl: 'https://customers.gitlab.com',
  renewSubscriptionUrl: 'https://customers.gitlab.com/gitlab/namespaces/22/renew',
  supportUrl: 'https://support.gitlab.com',
};

export const Suspended = Template.bind({});
Suspended.args = { ...defaultArgs, registryStatus: 'suspended', canRenewSubscription: true };

export const SuspendedSelfManagedViewer = Template.bind({});
SuspendedSelfManagedViewer.args = { ...defaultArgs, registryStatus: 'suspended' };

export const SuspendedGitLabComViewer = Template.bind({});
SuspendedGitLabComViewer.args = {
  ...defaultArgs,
  registryStatus: 'suspended',
  gitlabComSubscriptions: true,
};

export const LimitBlockedGitLabComBillingOwner = Template.bind({});
LimitBlockedGitLabComBillingOwner.args = {
  ...defaultArgs,
  registryStatus: 'limit_blocked',
  gitlabComSubscriptions: true,
  canRenewSubscription: true,
};

export const LimitBlockedGitLabComViewer = Template.bind({});
LimitBlockedGitLabComViewer.args = {
  ...defaultArgs,
  registryStatus: 'limit_blocked',
  gitlabComSubscriptions: true,
};

export const LimitBlockedSelfManaged = Template.bind({});
LimitBlockedSelfManaged.args = {
  ...defaultArgs,
  registryStatus: 'limit_blocked',
  canRenewSubscription: true,
};

export const LimitBlockedSelfManagedViewer = Template.bind({});
LimitBlockedSelfManagedViewer.args = { ...defaultArgs, registryStatus: 'limit_blocked' };
