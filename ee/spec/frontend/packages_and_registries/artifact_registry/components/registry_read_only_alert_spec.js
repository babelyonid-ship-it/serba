import { GlAlert, GlCollapse, GlLink, GlSprintf } from '@gitlab/ui';
import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import RegistryReadOnlyAlert from 'ee/packages_and_registries/artifact_registry/components/registry_read_only_alert.vue';

const SUBSCRIPTIONS_URL = 'https://customers.gitlab.com';
const SUPPORT_URL = 'https://support.gitlab.com';
const RENEW_SUBSCRIPTION_URL = 'https://customers.gitlab.com/gitlab/namespaces/22/renew';

describe('ArtifactRegistryReadOnlyAlert', () => {
  let wrapper;

  const findAlert = () => wrapper.findComponent(GlAlert);
  const findLinks = () => wrapper.findAllComponents(GlLink);
  const linkHrefs = () => findLinks().wrappers.map((link) => link.attributes('href'));
  const linkTexts = () => findLinks().wrappers.map((link) => link.text());

  const findRestoreStepsToggle = () => wrapper.findComponentByTestId('restore-steps-toggle');
  const findRestoreSteps = () => wrapper.findComponent(GlCollapse);

  const createComponent = ({
    registryStatus,
    gitlabComSubscriptions = false,
    canRenewSubscription = false,
  } = {}) => {
    wrapper = shallowMountExtended(RegistryReadOnlyAlert, {
      propsData: {
        registryStatus,
        gitlabComSubscriptions,
        canRenewSubscription,
        subscriptionsUrl: SUBSCRIPTIONS_URL,
        renewSubscriptionUrl: RENEW_SUBSCRIPTION_URL,
        supportUrl: SUPPORT_URL,
      },
      stubs: { GlAlert, GlSprintf },
    });
  };

  describe.each([null, 'active', 'disabled', 'blocked', 'unknown', 'something-unrecognized'])(
    'when the status is %s',
    (registryStatus) => {
      beforeEach(() => {
        createComponent({ registryStatus });
      });

      it('renders no alert', () => {
        expect(findAlert().exists()).toBe(false);
      });
    },
  );

  describe('when the status is suspended', () => {
    it('carries the id that disabled controls point to', () => {
      createComponent({ registryStatus: 'suspended' });

      expect(findAlert().attributes('id')).toBe('artifact-registry-read-only-alert');
    });

    describe.each`
      case                                                              | gitlabComSubscriptions
      ${'on Self-Managed or Dedicated, for an instance administrator'}  | ${false}
      ${'on GitLab.com subscriptions, for a user who can edit billing'} | ${true}
    `('$case', ({ gitlabComSubscriptions }) => {
      beforeEach(() => {
        createComponent({
          registryStatus: 'suspended',
          gitlabComSubscriptions,
          canRenewSubscription: true,
        });
      });

      it('renders a read-only warning with the Renew subscription button', () => {
        expect(findAlert().props()).toMatchObject({
          variant: 'warning',
          dismissible: false,
          title: 'Artifact Central is read-only',
          primaryButtonText: 'Renew subscription',
          primaryButtonLink: RENEW_SUBSCRIPTION_URL,
        });
        expect(findAlert().text()).toContain(
          'Your GitLab subscription no longer includes Artifact Central. You can only pull artifacts until you renew your subscription.',
        );
        expect(findAlert().text()).not.toContain('Contact your subscription owner');
      });
    });

    describe.each`
      case                                                                 | gitlabComSubscriptions
      ${'on Self-Managed or Dedicated, for a non-administrator'}           | ${false}
      ${'on GitLab.com subscriptions, for a user who cannot edit billing'} | ${true}
    `('$case', ({ gitlabComSubscriptions }) => {
      beforeEach(() => {
        createComponent({ registryStatus: 'suspended', gitlabComSubscriptions });
      });

      it('tells the user to contact the subscription owner, with no button', () => {
        expect(findAlert().props()).toMatchObject({
          title: 'Artifact Central is read-only',
          primaryButtonText: null,
          primaryButtonLink: null,
        });
        expect(findAlert().text()).toContain(
          'Your GitLab subscription no longer includes Artifact Central. Contact your subscription owner to renew. Until then, you can only pull artifacts.',
        );
        expect(findAlert().text()).not.toContain('until you renew your subscription');
      });
    });
  });

  describe('when the status is limit_blocked', () => {
    describe('on GitLab.com subscriptions, for a user who can edit billing', () => {
      beforeEach(() => {
        createComponent({
          registryStatus: 'limit_blocked',
          gitlabComSubscriptions: true,
          canRenewSubscription: true,
        });
      });

      it('renders a read-only warning that links to the Customers Portal', () => {
        expect(findAlert().props()).toMatchObject({
          variant: 'warning',
          dismissible: false,
          title: 'Pushes to Artifact Central are blocked',
          primaryButtonText: 'Go to Customers Portal',
          primaryButtonLink: SUBSCRIPTIONS_URL,
        });
        expect(findAlert().text()).toContain(
          "You can pull and delete artifacts and repositories, but you can't push or make other changes.",
        );
        expect(findAlert().text()).not.toContain('Contact your subscription owner');
      });

      it('hides the steps to restore pushes until the toggle opens them', async () => {
        expect(findRestoreStepsToggle().attributes('aria-expanded')).toBe('false');
        expect(findRestoreStepsToggle().attributes('aria-controls')).toBe(
          findRestoreSteps().attributes('id'),
        );
        expect(findRestoreSteps().props('visible')).toBe(false);

        findRestoreStepsToggle().vm.$emit('click');
        await nextTick();

        expect(findRestoreStepsToggle().attributes('aria-expanded')).toBe('true');
        expect(findRestoreSteps().props('visible')).toBe(true);
      });

      it('names every cause as a step, linking only Support since the button opens the Customers Portal', () => {
        expect(findRestoreStepsToggle().text()).toBe('How to restore pushes');
        expect(findRestoreSteps().text()).toContain(
          "If you haven't, accept the usage billing terms in Customers Portal.",
        );
        expect(findRestoreSteps().text()).toContain(
          'Check if the Artifact Central spend control must be increased in Customers Portal.',
        );
        expect(findRestoreSteps().text()).toContain(
          'If you reached the GitLab Credits usage limit, contact Support.',
        );
        expect(wrapper.findAll('li')).toHaveLength(3);
        expect(linkTexts()).toEqual(['contact Support']);
        expect(linkHrefs()).toEqual([SUPPORT_URL]);
        expect(findLinks().at(0).attributes('target')).toBe('_blank');
        expect(findLinks().at(0).props('showExternalIcon')).toBe(true);
      });
    });

    describe('on GitLab.com subscriptions, for a user who cannot edit billing', () => {
      beforeEach(() => {
        createComponent({ registryStatus: 'limit_blocked', gitlabComSubscriptions: true });
      });

      it('tells the user to contact the subscription owner, with no steps or button', () => {
        expect(findAlert().props()).toMatchObject({
          title: 'Pushes to Artifact Central are blocked',
          primaryButtonText: null,
          primaryButtonLink: null,
        });
        expect(findAlert().text()).toContain(
          "You can pull and delete artifacts and repositories, but you can't push or make other changes. Contact your subscription owner for assistance.",
        );
        expect(findRestoreStepsToggle().exists()).toBe(false);
        expect(findRestoreSteps().exists()).toBe(false);
        expect(findLinks()).toHaveLength(0);
      });
    });

    describe('on Self-Managed or Dedicated, for an instance administrator', () => {
      beforeEach(() => {
        createComponent({ registryStatus: 'limit_blocked', canRenewSubscription: true });
      });

      it('names only the overage terms, with the button as its only link', () => {
        expect(findAlert().props()).toMatchObject({
          title: 'Pushes to Artifact Central are blocked',
          primaryButtonText: 'Go to Customers Portal',
          primaryButtonLink: SUBSCRIPTIONS_URL,
        });
        expect(findAlert().text()).toContain(
          'You can pull and delete artifacts, but pushes are blocked until someone accepts the usage billing terms for your subscription.',
        );
        expect(findAlert().text()).toContain(
          'Accept the terms in Customers Portal, or contact your subscription owner.',
        );
        expect(wrapper.find('strong').text()).toBe('Customers Portal');
        expect(wrapper.findAll('li')).toHaveLength(0);
        expect(findLinks()).toHaveLength(0);
      });

      it('carries the id that disabled controls point to', () => {
        expect(findAlert().attributes('id')).toBe('artifact-registry-read-only-alert');
      });
    });

    describe('on Self-Managed or Dedicated, for a non-administrator', () => {
      beforeEach(() => {
        createComponent({ registryStatus: 'limit_blocked' });
      });

      it('tells the user to contact an administrator, with no button', () => {
        expect(findAlert().props()).toMatchObject({
          title: 'Pushes to Artifact Central are blocked',
          primaryButtonText: null,
          primaryButtonLink: null,
        });
        expect(findAlert().text()).toContain(
          'You can pull and delete artifacts, but pushes are blocked until your subscription owner accepts on-demand billing. Contact your administrator for assistance.',
        );
        expect(findAlert().text()).not.toContain('Customers Portal');
        expect(findLinks()).toHaveLength(0);
      });
    });
  });
});
