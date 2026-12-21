import { GlButton, GlIntersectionObserver } from '@gitlab/ui';
import { nextTick } from 'vue';
import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import Tracking from '~/tracking';
import { TRACKING_CONTEXT_SCHEMA } from '~/experimentation/constants';
import OrbitDiscoveryCard from 'ee/orbit/components/discovery/orbit_discovery_card.vue';

describe('OrbitDiscoveryCard', () => {
  let wrapper;

  const experimentData = { experiment: 'orbit_discovery_card', variant: 'candidate', key: 'abc' };
  const experimentContext = { schema: TRACKING_CONTEXT_SCHEMA, data: experimentData };

  const findText = () => wrapper.findByTestId('orbit-discovery-card-text');
  const findSetUpButton = () => wrapper.findByTestId('orbit-discovery-card-set-up');
  const findButtons = () => wrapper.findAllComponents(GlButton);
  const findDismissButton = () => wrapper.findByTestId('orbit-discovery-card-dismiss');

  const createComponent = (props = {}) => {
    wrapper = mountExtended(OrbitDiscoveryCard, {
      propsData: {
        text: 'View connections between projects',
        setUpPath: '/groups/fernbrook/-/settings/orbit',
        page: 'project_overview',
        experimentContext: experimentData,
        ...props,
      },
    });
  };

  beforeEach(() => {
    jest.spyOn(Tracking, 'event').mockImplementation(() => {});
    createComponent();
  });

  it('renders the text as a heading', () => {
    expect(findText().text()).toBe('View connections between projects');
    expect(findText().element.tagName).toBe('H3');
  });

  it('puts the set up button before the dismiss button for the keyboard', () => {
    const testIds = wrapper.findAll('a, button').wrappers.map((el) => el.attributes('data-testid'));

    expect(testIds).toEqual(['orbit-discovery-card-set-up', 'orbit-discovery-card-dismiss']);
  });

  it('links the set up button to the given path', () => {
    expect(findSetUpButton().text()).toBe('Set up GitLab Orbit');
    expect(findSetUpButton().attributes('href')).toBe(
      '/groups/fernbrook/-/settings/orbit?discovery_source=project_overview',
    );
  });

  it('gives the dismiss button an accessible name', () => {
    expect(findDismissButton().attributes('aria-label')).toBe('Dismiss GitLab Orbit offer');
  });

  it('does not emit dismiss before the dismiss button is clicked', () => {
    expect(wrapper.emitted('dismiss')).toBeUndefined();
  });

  describe('when the dismiss button is clicked', () => {
    beforeEach(() => {
      findDismissButton().findComponent(GlButton).vm.$emit('click');
    });

    it('emits dismiss', () => {
      expect(wrapper.emitted('dismiss')).toHaveLength(1);
    });

    it('tracks the dismissal with the page', () => {
      expect(Tracking.event).toHaveBeenCalledWith(undefined, 'dismiss_orbit_discovery_card', {
        label: 'project_overview',
        context: experimentContext,
      });
    });
  });

  describe('when the card is dismissed with other controls on the page', () => {
    beforeEach(async () => {
      setHTMLFixture(
        '<button id="before">Before</button><div id="mount"></div><button disabled tabindex="0">Disabled</button><button aria-disabled="true">Unavailable</button><button id="after">After</button>',
      );
      wrapper = mountExtended(OrbitDiscoveryCard, {
        attachTo: '#mount',
        propsData: {
          text: 'View connections between projects',
          setUpPath: '/groups/fernbrook/-/settings/orbit',
          page: 'project_overview',
          experimentContext: experimentData,
        },
      });

      findDismissButton().trigger('click');
      await nextTick();
    });

    afterEach(() => {
      resetHTMLFixture();
    });

    it('moves focus to the next control after the card that is not disabled', () => {
      expect(document.activeElement.id).toBe('after');
    });
  });

  it('does not track a view before the card comes into view', () => {
    expect(Tracking.event).not.toHaveBeenCalled();
  });

  describe('when the card comes into view', () => {
    beforeEach(() => {
      wrapper.findComponent(GlIntersectionObserver).vm.$emit('appear');
    });

    it('tracks the view with the page', () => {
      expect(Tracking.event).toHaveBeenCalledWith(undefined, 'view_orbit_discovery_card', {
        label: 'project_overview',
        context: experimentContext,
      });
    });
  });

  describe('when the set up button is clicked', () => {
    beforeEach(() => {
      findButtons().at(0).vm.$emit('click');
    });

    it('tracks the click with the page', () => {
      expect(Tracking.event).toHaveBeenCalledWith(
        undefined,
        'click_set_up_on_orbit_discovery_card',
        {
          label: 'project_overview',
          context: experimentContext,
        },
      );
    });
  });
});
