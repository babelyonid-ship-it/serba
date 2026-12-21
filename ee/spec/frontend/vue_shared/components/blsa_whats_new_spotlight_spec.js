import { GlAlert, GlButton, GlLink } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { makeMockUserGroupCalloutDismisser } from 'helpers/mock_user_group_callout_dismisser';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import UserGroupCalloutDismisser from '~/vue_shared/components/user_group_callout_dismisser.vue';
import BlsaWhatsNewSpotlight from 'ee/vue_shared/components/blsa_whats_new_spotlight.vue';

describe('BlsaWhatsNewSpotlight', () => {
  let wrapper;
  let dismissSpy;

  const createComponent = ({
    canAct = true,
    shouldShowCallout = true,
    modelSelectionPath = '/groups/test/-/settings/gitlab_duo/model_selection',
  } = {}) => {
    dismissSpy = jest.fn();

    wrapper = shallowMountExtended(BlsaWhatsNewSpotlight, {
      propsData: { canAct, modelSelectionPath },
      provide: {
        rootGroupId: 7,
      },
      stubs: {
        GlAlert,
        UserGroupCalloutDismisser: makeMockUserGroupCalloutDismisser({
          dismiss: dismissSpy,
          shouldShowCallout,
        }),
      },
    });
  };

  const findDismisser = () => wrapper.findComponent(UserGroupCalloutDismisser);
  const findAlert = () => wrapper.findComponent(GlAlert);
  const findSelectModelButton = () => wrapper.findComponent(GlButton);
  const findLearnMoreLink = () => wrapper.findComponent(GlLink);
  const findNoPermissionNote = () => wrapper.findByTestId('blsa-spotlight-no-permission');

  it('passes the feature name, root group id, and skip-query to the dismisser', () => {
    createComponent();

    expect(findDismisser().props()).toMatchObject({
      featureName: 'blsa_fable_selection_spotlight',
      groupId: 7,
      skipQuery: true,
    });
  });

  it('renders the locked title and body copy', () => {
    createComponent();

    expect(findAlert().props('title')).toBe('Business Logic Security Analyzer');
    expect(wrapper.text()).toContain(
      'For a deeper scan on the repositories that matter most, select Claude Fable 5.2 under Model selection; it takes longer and uses more credits than the default model.',
    );
    expect(wrapper.text()).toContain('Scans use GitLab Credits.');
    expect(wrapper.text()).not.toContain('Mythos');
    expect(wrapper.text()).toContain('Open beta for Ultimate groups on GitLab.com');
  });

  it('renders the select model button pointing at the group Model selection page', () => {
    createComponent();

    expect(findSelectModelButton().attributes('href')).toBe(
      '/groups/test/-/settings/gitlab_duo/model_selection',
    );
    expect(findSelectModelButton().text()).toBe('Select Claude Fable 5.2');
  });

  it('renders the Learn more link pointing at the BLSA docs page', () => {
    createComponent();

    expect(findLearnMoreLink().attributes('href')).toContain(
      'user/application_security/business_logic_scanning',
    );
    expect(findLearnMoreLink().text()).toBe('Learn more');
  });

  describe('when the user can act (is a group Owner)', () => {
    beforeEach(() => {
      createComponent({ canAct: true });
    });

    it('does not render the no-permission note', () => {
      expect(findNoPermissionNote().exists()).toBe(false);
    });

    it('renders the button', () => {
      expect(findSelectModelButton().exists()).toBe(true);
    });
  });

  describe('when the Model selection page does not list the analyzer', () => {
    it('renders no button and no no-permission note for an Owner', () => {
      createComponent({ canAct: true, modelSelectionPath: '' });

      expect(findSelectModelButton().exists()).toBe(false);
      expect(findNoPermissionNote().exists()).toBe(false);
    });
  });

  describe('when the user cannot act', () => {
    beforeEach(() => {
      createComponent({ canAct: false });
    });

    it('renders the no-permission note and no button', () => {
      expect(findNoPermissionNote().text()).toBe(
        'A group Owner can select Claude Fable 5.2 under Model selection.',
      );
      expect(findSelectModelButton().exists()).toBe(false);
    });
  });

  describe('when the dismisser reports the callout should not be shown', () => {
    beforeEach(() => {
      createComponent({ shouldShowCallout: false });
    });

    it('keeps the dismisser mounted but hides the alert', () => {
      expect(findDismisser().exists()).toBe(true);
      expect(findAlert().exists()).toBe(false);
    });
  });

  describe('when the alert is dismissed', () => {
    beforeEach(() => {
      createComponent();

      findAlert().vm.$emit('dismiss');
    });

    it('calls through to the dismisser dismiss function', () => {
      expect(dismissSpy).toHaveBeenCalled();
    });
  });

  describe('tracking', () => {
    const { bindInternalEventDocument } = useMockInternalEventsTracking();
    let trackEventSpy;

    describe('when the spotlight becomes visible', () => {
      beforeEach(() => {
        ({ trackEventSpy } = bindInternalEventDocument());
        createComponent();
      });

      it('tracks a view event', () => {
        expect(trackEventSpy).toHaveBeenCalledWith('view_blsa_whats_new_spotlight', {}, undefined);
      });
    });

    describe('when the callout should not be shown', () => {
      beforeEach(() => {
        ({ trackEventSpy } = bindInternalEventDocument());
        createComponent({ shouldShowCallout: false });
      });

      it('does not track a view event', () => {
        expect(trackEventSpy).not.toHaveBeenCalled();
      });
    });

    describe('when the select model button is clicked', () => {
      beforeEach(() => {
        createComponent();
        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));

        findSelectModelButton().vm.$emit('click');
      });

      it('tracks a click event', () => {
        expect(trackEventSpy).toHaveBeenCalledWith(
          'click_select_model_blsa_spotlight',
          {},
          undefined,
        );
      });
    });

    describe('when Learn more is clicked', () => {
      beforeEach(() => {
        createComponent();
        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));

        findLearnMoreLink().vm.$emit('click');
      });

      it('tracks a click event', () => {
        expect(trackEventSpy).toHaveBeenCalledWith(
          'click_learn_more_blsa_spotlight',
          {},
          undefined,
        );
      });
    });

    it('tracks a hide event before dismissing', () => {
      createComponent();
      ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));

      findAlert().vm.$emit('dismiss');

      expect(trackEventSpy).toHaveBeenCalledWith('hide_blsa_whats_new_spotlight', {}, undefined);
      expect(dismissSpy).toHaveBeenCalled();
    });
  });
});
