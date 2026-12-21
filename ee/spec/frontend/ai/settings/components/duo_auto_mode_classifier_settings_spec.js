import { nextTick } from 'vue';
import { GlExperimentBadge, GlFormCheckbox } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import DuoAutoModeClassifierSettings from 'ee/ai/settings/components/duo_auto_mode_classifier_settings.vue';
import HelpPageLink from '~/vue_shared/components/help_page_link/help_page_link.vue';
import HelpPopover from '~/vue_shared/components/help_popover.vue';

describe('DuoAutoModeClassifierSettings', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(DuoAutoModeClassifierSettings, {
      propsData: {
        experimentFeaturesEnabled: true,
        ...props,
      },
      stubs: { GlFormCheckbox },
    });
  };

  const findCheckbox = () => wrapper.findComponent(GlFormCheckbox);
  const findFeaturePreviewHint = () =>
    wrapper.findByTestId('auto-mode-classifier-feature-preview-hint');
  const findPopover = () => wrapper.findComponent(HelpPopover);

  it('renders no heading of its own', () => {
    createComponent();

    expect(wrapper.find('h2, h3, h4').exists()).toBe(false);
  });

  it('renders the checkbox label and the beta badge', () => {
    createComponent();

    expect(findCheckbox().text()).toContain('Review auto mode tool calls with a classifier');
    expect(wrapper.findComponent(GlExperimentBadge).props('type')).toBe('beta');
  });

  it('says where the classifier sends data', () => {
    createComponent();

    expect(findCheckbox().text()).toContain(
      "The classifier sends the user's recent messages, the agent's recent tool calls, and the pending tool call to an OpenAI model.",
    );
  });

  it('links the popover to the auto mode docs', () => {
    createComponent();

    expect(findPopover().props('ariaLabel')).toBe('About the auto mode classifier');
    expect(findPopover().findComponent(HelpPageLink).props()).toMatchObject({
      href: 'user/gitlab_duo_cli/use',
      anchor: 'auto-mode',
    });
  });

  describe('when Feature preview is off', () => {
    beforeEach(() => {
      createComponent({ experimentFeaturesEnabled: false, autoModeClassifierEnabled: true });
    });

    it('disables and unchecks the checkbox', () => {
      expect(findCheckbox().props('disabled')).toBe(true);
      expect(findCheckbox().props('checked')).toBe(false);
    });

    it('shows the Feature preview hint', () => {
      expect(findFeaturePreviewHint().exists()).toBe(true);
    });
  });

  describe('when auto mode is always off', () => {
    beforeEach(() => {
      createComponent({ autoModeEnabled: false, autoModeClassifierEnabled: true });
    });

    it('disables and unchecks the checkbox', () => {
      expect(findCheckbox().props('disabled')).toBe(true);
      expect(findCheckbox().props('checked')).toBe(false);
    });

    it('does not show the Feature preview hint', () => {
      expect(findFeaturePreviewHint().exists()).toBe(false);
    });
  });

  describe('when Feature preview is on', () => {
    it('enables the checkbox and hides the Feature preview hint', () => {
      createComponent();

      expect(findCheckbox().props('disabled')).toBe(false);
      expect(findFeaturePreviewHint().exists()).toBe(false);
    });

    it.each`
      autoModeClassifierEnabled | checked
      ${null}                   | ${false}
      ${true}                   | ${true}
      ${false}                  | ${false}
    `(
      'renders checked as $checked for a saved value of $autoModeClassifierEnabled',
      ({ autoModeClassifierEnabled, checked }) => {
        createComponent({ autoModeClassifierEnabled });

        expect(findCheckbox().props('checked')).toBe(checked);
      },
    );
  });

  describe('when the checkbox changes from the saved value', () => {
    beforeEach(async () => {
      createComponent({ autoModeClassifierEnabled: false });
      findCheckbox().vm.$emit('change', true);
      await nextTick();
    });

    it('emits the new value', () => {
      expect(wrapper.emitted('change')).toEqual([[true]]);
    });

    describe('and back to the saved value', () => {
      beforeEach(async () => {
        findCheckbox().vm.$emit('change', false);
        await nextTick();
      });

      it('emits null', () => {
        expect(wrapper.emitted('change')).toEqual([[true], [null]]);
      });
    });

    describe('and auto mode is set to always off', () => {
      beforeEach(async () => {
        await wrapper.setProps({ autoModeEnabled: false });
      });

      it('emits null so the hidden change is not saved', () => {
        expect(wrapper.emitted('change')).toEqual([[true], [null]]);
      });
    });

    describe('and Feature preview is turned off', () => {
      beforeEach(async () => {
        await wrapper.setProps({ experimentFeaturesEnabled: false });
      });

      it('emits null so the hidden change is not saved', () => {
        expect(wrapper.emitted('change')).toEqual([[true], [null]]);
      });

      describe('and back on', () => {
        beforeEach(async () => {
          await wrapper.setProps({ experimentFeaturesEnabled: true });
        });

        it('emits the change again', () => {
          expect(wrapper.emitted('change')).toEqual([[true], [null], [true]]);
        });
      });
    });
  });
});
