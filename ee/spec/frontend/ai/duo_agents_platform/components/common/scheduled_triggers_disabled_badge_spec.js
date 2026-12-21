import { GlBadge } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import ScheduledTriggersDisabledBadge from 'ee/ai/duo_agents_platform/components/common/scheduled_triggers_disabled_badge.vue';

describe('ScheduledTriggersDisabledBadge', () => {
  let wrapper;

  const createComponent = ({ scheduled = true, active = true, duoSettings = {} } = {}) => {
    wrapper = shallowMountExtended(ScheduledTriggersDisabledBadge, {
      propsData: { scheduled, active },
      provide: { duoSettings },
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
    });
  };

  const findBadge = () => wrapper.findComponent(GlBadge);

  describe('visibility', () => {
    describe('when the trigger is scheduled and the setting is off', () => {
      beforeEach(() => {
        createComponent({ scheduled: true, duoSettings: { duoScheduledTriggersEnabled: false } });
      });

      it('renders', () => {
        expect(findBadge().exists()).toBe(true);
      });
    });

    describe('when the setting is on', () => {
      beforeEach(() => {
        createComponent({ scheduled: true, duoSettings: { duoScheduledTriggersEnabled: true } });
      });

      it('is hidden', () => {
        expect(findBadge().exists()).toBe(false);
      });
    });

    describe('when the trigger is not scheduled', () => {
      beforeEach(() => {
        createComponent({ scheduled: false, duoSettings: { duoScheduledTriggersEnabled: false } });
      });

      it('is hidden', () => {
        expect(findBadge().exists()).toBe(false);
      });
    });

    describe('when the trigger is not active', () => {
      beforeEach(() => {
        createComponent({ active: false, duoSettings: { duoScheduledTriggersEnabled: false } });
      });

      it('is hidden', () => {
        expect(findBadge().exists()).toBe(false);
      });
    });

    describe('when the setting was never provided', () => {
      beforeEach(() => {
        createComponent({ scheduled: true, duoSettings: {} });
      });

      it('is hidden', () => {
        expect(findBadge().exists()).toBe(false);
      });
    });

    describe('when beta features are off', () => {
      beforeEach(() => {
        createComponent({
          scheduled: true,
          duoSettings: { duoBetaFeaturesEnabled: false, duoScheduledTriggersEnabled: true },
        });
      });

      it('renders even with the setting on', () => {
        expect(findBadge().exists()).toBe(true);
      });
    });
  });

  describe('tooltip', () => {
    const findTooltip = () => getBinding(findBadge().element, 'gl-tooltip').value;

    describe('when only the setting is off', () => {
      beforeEach(() => {
        createComponent({ duoSettings: { duoScheduledTriggersEnabled: false } });
      });

      it('names the setting', () => {
        expect(findTooltip()).toBe(
          'Scheduled automations are turned off in GitLab Duo settings. This schedule is kept but does not run.',
        );
      });
    });

    describe('when beta features are off', () => {
      beforeEach(() => {
        createComponent({ duoSettings: { duoBetaFeaturesEnabled: false } });
      });

      it('names beta features', () => {
        expect(findTooltip()).toBe(
          'Scheduled automations need experiment and beta features. This schedule is kept but does not run.',
        );
      });
    });

    describe('when beta features and the setting are both off', () => {
      beforeEach(() => {
        createComponent({
          duoSettings: { duoBetaFeaturesEnabled: false, duoScheduledTriggersEnabled: false },
        });
      });

      it('names beta features first, so it does not point at the wrong switch', () => {
        expect(findTooltip()).toBe(
          'Scheduled automations need experiment and beta features. This schedule is kept but does not run.',
        );
      });
    });
  });

  it('marks the row without competing with the page-level alert', () => {
    createComponent({ scheduled: true, duoSettings: { duoScheduledTriggersEnabled: false } });

    expect(findBadge().props('variant')).toBe('neutral');
    expect(findBadge().props('icon')).toBe('clock');
    expect(findBadge().text()).toBe('Not running');
  });
});
