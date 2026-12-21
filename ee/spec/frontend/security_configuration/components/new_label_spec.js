import { nextTick } from 'vue';
import { GlBadge } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { makeMockUserCalloutDismisser } from 'helpers/mock_user_callout_dismisser';
import NewLabel from 'ee/security_configuration/components/new_label.vue';

describe('NewLabel', () => {
  let wrapper;
  let dismissSpy;
  let UserCalloutDismisserStub;

  const featureName = 'triage_and_remediation_tab_new_label';

  const createComponent = ({
    showNewLabels = true,
    shouldShowCallout = true,
    dismissOnShow = false,
    dismisser,
  } = {}) => {
    dismissSpy = jest.fn();
    UserCalloutDismisserStub =
      dismisser ||
      makeMockUserCalloutDismisser({
        dismiss: dismissSpy,
        shouldShowCallout,
      });

    wrapper = shallowMountExtended(NewLabel, {
      propsData: { featureName, dismissOnShow },
      provide: { showNewLabels },
      stubs: { UserCalloutDismisser: UserCalloutDismisserStub },
    });
  };

  const findBadge = () => wrapper.findComponent(GlBadge);
  const findDismisser = () => wrapper.findComponent(UserCalloutDismisserStub);

  describe('when the labels are on and the callout has not been dismissed', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders an info badge reading New', () => {
      expect(findBadge().props('variant')).toBe('info');
      expect(findBadge().text()).toBe('New');
    });

    it('passes the feature name to the callout dismisser', () => {
      expect(findDismisser().props('featureName')).toBe(featureName);
    });

    describe('when dismiss is called', () => {
      it('dismisses the callout', () => {
        wrapper.vm.dismiss();

        expect(dismissSpy).toHaveBeenCalledTimes(1);
      });
    });

    describe('when the callout is already dismissed', () => {
      beforeEach(() => {
        createComponent({
          dismisser: {
            props: ['featureName'],
            data: () => ({ shouldShowCallout: false, isDismissed: true }),
            methods: { dismiss: () => dismissSpy() },
            render() {
              return this.$scopedSlots.default({ shouldShowCallout: false });
            },
          },
        });
      });

      it('does not dismiss again', () => {
        wrapper.vm.dismiss();

        expect(dismissSpy).not.toHaveBeenCalled();
      });
    });
  });

  describe('with dismissOnShow', () => {
    describe('when dismissOnShow is off', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not dismiss by itself', () => {
        expect(dismissSpy).not.toHaveBeenCalled();
      });
    });

    it('dismisses the callout once, as soon as the label is shown', () => {
      createComponent({ dismissOnShow: true });

      expect(dismissSpy).toHaveBeenCalledTimes(1);
    });

    describe('when the callout was already dismissed', () => {
      beforeEach(() => {
        createComponent({ dismissOnShow: true, shouldShowCallout: false });
      });

      it('does not dismiss', () => {
        expect(dismissSpy).not.toHaveBeenCalled();
        expect(findBadge().exists()).toBe(false);
      });
    });

    describe('when the labels are off', () => {
      beforeEach(() => {
        createComponent({ dismissOnShow: true, showNewLabels: false });
      });

      it('does not dismiss', () => {
        expect(dismissSpy).not.toHaveBeenCalled();
      });
    });

    it('keeps showing the label for the rest of the page view after dismissing', async () => {
      dismissSpy = jest.fn();
      // A dismisser whose callout state flips to "dismissed" when dismiss is called, like the real one.
      const StatefulDismisser = {
        props: ['featureName'],
        data: () => ({ shouldShowCallout: true }),
        methods: {
          dismiss() {
            dismissSpy();
            this.shouldShowCallout = false;
          },
        },
        render() {
          return this.$scopedSlots.default({ shouldShowCallout: this.shouldShowCallout });
        },
      };

      createComponent({ dismissOnShow: true, dismisser: StatefulDismisser });
      await nextTick();

      expect(dismissSpy).toHaveBeenCalledTimes(1);
      expect(findBadge().exists()).toBe(true);
    });
  });

  describe('when the callout was already dismissed', () => {
    beforeEach(() => {
      createComponent({ shouldShowCallout: false });
    });

    it('does not render the badge', () => {
      expect(findBadge().exists()).toBe(false);
    });
  });

  describe('when the labels are off', () => {
    beforeEach(() => {
      createComponent({ showNewLabels: false });
    });

    it('does not render the badge or query the callout', () => {
      expect(findBadge().exists()).toBe(false);
      expect(findDismisser().exists()).toBe(false);
    });

    describe('when dismiss is called', () => {
      it('does nothing', () => {
        expect(() => wrapper.vm.dismiss()).not.toThrow();
        expect(dismissSpy).not.toHaveBeenCalled();
      });
    });
  });
});
