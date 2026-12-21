import { GlModal } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import TrialTermsModal from 'ee/packages_and_registries/artifact_registry/setup/components/trial_terms_modal.vue';
import { stubComponent } from 'helpers/stub_component';

describe('ArtifactRegistryTrialTermsModal', () => {
  let wrapper;

  const findModal = () => wrapper.findComponent(GlModal);
  const findAllowance = () => wrapper.findByTestId('trial-terms-allowance');
  const findEndTerms = () => wrapper.findByTestId('trial-terms-end');
  const findCreditsLink = () => wrapper.findByTestId('trial-terms-credits-link');

  const createComponent = ({ props = {} } = {}) => {
    wrapper = shallowMountExtended(TrialTermsModal, {
      propsData: { visible: true, durationDays: 30, ...props },
      stubs: { GlModal: stubComponent(GlModal) },
    });
  };

  describe('without credits', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows the modal', () => {
      expect(findModal().props('visible')).toBe(true);
    });

    it('names the trial and its length', () => {
      expect(findModal().props('title')).toBe('Start a free 30-day trial of Artifact Central');
      expect(findModal().props('actionPrimary').text).toBe('Start 30-day trial');
      expect(findModal().props('actionCancel').text).toBe('Cancel');
    });

    it('describes a time-only trial', () => {
      expect(findAllowance().text()).toBe(
        'Your organization can use Artifact Central for free for 30 days, across all its groups and projects.',
      );
    });

    it('says what happens at the end of the trial', () => {
      expect(findEndTerms().text()).toBe(
        'When the trial ends, Artifact Central keeps working if your subscription accepted the usage billing terms. If not, pushes stop until your subscription owner accepts them. Pulls continue to work.',
      );
    });

    it('links to what GitLab Credits are', () => {
      expect(findCreditsLink().text()).toBe('What are GitLab Credits?');
      expect(findCreditsLink().attributes('href')).toBe('/help/subscriptions/gitlab_credits');
    });
  });

  describe.each`
    durationDays | initialCredits | allowance
    ${1}         | ${null}        | ${'Your organization can use Artifact Central for free for 1 day, across all its groups and projects.'}
    ${1}         | ${1500}        | ${"Your organization gets 1,500 free GitLab Credits to use across all its groups and projects. The trial ends after 1 day or after you've used all the credits, whichever comes first."}
    ${30}        | ${300}         | ${"Your organization gets 300 free GitLab Credits to use across all its groups and projects. The trial ends after 30 days or after you've used all the credits, whichever comes first."}
    ${30}        | ${1}           | ${"Your organization gets 1 free GitLab Credit to use across all its groups and projects. The trial ends after 30 days or after you've used all the credits, whichever comes first."}
  `(
    'with $durationDays days and $initialCredits credits',
    ({ durationDays, initialCredits, allowance }) => {
      beforeEach(() => {
        createComponent({ props: { durationDays, initialCredits } });
      });

      it('pluralizes the days and the credits apart, and formats the credits', () => {
        expect(findAllowance().text()).toBe(allowance);
      });
    },
  );

  describe('events', () => {
    beforeEach(() => {
      createComponent();
    });

    describe('when the primary action is selected', () => {
      beforeEach(() => {
        findModal().vm.$emit('primary');
      });

      it('confirms', () => {
        expect(wrapper.emitted('confirm')).toEqual([[]]);
      });
    });

    describe('when the visibility changes', () => {
      beforeEach(() => {
        findModal().vm.$emit('change', false);
      });

      it('passes it on, so the parent can close it', () => {
        expect(wrapper.emitted('change')).toEqual([[false]]);
      });
    });
  });
});
