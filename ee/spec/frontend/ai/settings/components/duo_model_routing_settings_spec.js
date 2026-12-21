import { nextTick } from 'vue';
import { GlExperimentBadge, GlFormCheckbox } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import DuoModelRoutingSettings from 'ee/ai/settings/components/duo_model_routing_settings.vue';
import HelpPageLink from '~/vue_shared/components/help_page_link/help_page_link.vue';
import HelpPopover from '~/vue_shared/components/help_popover.vue';

describe('DuoModelRoutingSettings', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(DuoModelRoutingSettings, {
      propsData: {
        experimentFeaturesEnabled: true,
        ...props,
      },
      stubs: { GlFormCheckbox },
    });
  };

  const findCheckbox = () => wrapper.findComponent(GlFormCheckbox);
  const findFeaturePreviewHint = () =>
    wrapper.findByTestId('auto-model-routing-feature-preview-hint');
  const findPopover = () => wrapper.findComponent(HelpPopover);

  it('renders the section heading', () => {
    createComponent();

    expect(wrapper.find('h2').text()).toBe('Model routing');
  });

  it('renders the heading with the sectioned heading tag', () => {
    createComponent({ sectioned: true, sectionedHeadingTag: 'h4' });

    expect(wrapper.find('h4').text()).toBe('Model routing');
    expect(wrapper.find('h4').classes()).toContain('gl-heading-4');
  });

  it('renders the checkbox label', () => {
    createComponent();

    expect(findCheckbox().text()).toContain('Allow auto model routing for GitLab Duo Developer');
  });

  it('renders the experiment badge', () => {
    createComponent();

    expect(wrapper.findComponent(GlExperimentBadge).props('type')).toBe('experiment');
  });

  it('renders the help popover', () => {
    createComponent();

    expect(findPopover().text()).toContain(
      'Allow GitLab to select and change models automatically for GitLab Duo Developer.',
    );
    expect(findPopover().props('ariaLabel')).toBe('About auto model routing');
  });

  it('links the popover to the used models docs', () => {
    createComponent();

    const link = findPopover().findComponent(HelpPageLink);

    expect(link.props()).toMatchObject({
      href: 'user/duo_agent_platform/model_selection',
      anchor: 'used-models',
    });
    expect(link.text()).toBe('Which models does GitLab use?');
  });

  describe('when Feature preview is off', () => {
    beforeEach(() => {
      createComponent({ experimentFeaturesEnabled: false, autoModelRoutingEnabled: true });
    });

    it('disables the checkbox', () => {
      expect(findCheckbox().props('disabled')).toBe(true);
    });

    it('unchecks the checkbox, even if Auto is saved as on', () => {
      expect(findCheckbox().props('checked')).toBe(false);
    });

    it('shows the Feature preview hint', () => {
      expect(findFeaturePreviewHint().exists()).toBe(true);
    });
  });

  describe('when Feature preview is on', () => {
    it('enables the checkbox', () => {
      createComponent();

      expect(findCheckbox().props('disabled')).toBe(false);
    });

    it('hides the Feature preview hint', () => {
      createComponent();

      expect(findFeaturePreviewHint().exists()).toBe(false);
    });

    describe.each`
      autoModelRoutingEnabled | checked
      ${null}                 | ${false}
      ${true}                 | ${true}
      ${false}                | ${false}
    `('when Auto is saved as $autoModelRoutingEnabled', ({ autoModelRoutingEnabled, checked }) => {
      beforeEach(() => {
        createComponent({ autoModelRoutingEnabled });
      });

      it(`renders checked as ${checked}`, () => {
        expect(findCheckbox().props('checked')).toBe(checked);
      });
    });
  });

  describe('when Feature preview is turned on in the form', () => {
    describe.each`
      autoModelRoutingEnabled | checked
      ${null}                 | ${true}
      ${true}                 | ${true}
      ${false}                | ${false}
    `('when Auto is saved as $autoModelRoutingEnabled', ({ autoModelRoutingEnabled, checked }) => {
      beforeEach(async () => {
        createComponent({ experimentFeaturesEnabled: false, autoModelRoutingEnabled });

        await wrapper.setProps({ experimentFeaturesEnabled: true });
      });

      it(`renders checked as ${checked}`, () => {
        expect(findCheckbox().props('checked')).toBe(checked);
      });
    });
  });

  describe('when Feature preview is turned off and on again in the form', () => {
    describe.each`
      autoModelRoutingEnabled | checked
      ${null}                 | ${true}
      ${true}                 | ${true}
      ${false}                | ${false}
    `('when Auto is saved as $autoModelRoutingEnabled', ({ autoModelRoutingEnabled, checked }) => {
      beforeEach(async () => {
        createComponent({ autoModelRoutingEnabled });

        await wrapper.setProps({ experimentFeaturesEnabled: false });
        await wrapper.setProps({ experimentFeaturesEnabled: true });
      });

      it(`renders checked as ${checked}`, () => {
        expect(findCheckbox().props('checked')).toBe(checked);
      });
    });
  });

  describe('when the checkbox changes', () => {
    beforeEach(async () => {
      createComponent({ autoModelRoutingEnabled: null });

      findCheckbox().vm.$emit('change', true);
      await nextTick();
    });

    it('emits the new value', () => {
      expect(wrapper.emitted('change')).toEqual([[true]]);
    });

    it('renders the new value', () => {
      expect(findCheckbox().props('checked')).toBe(true);
    });

    describe('when Feature preview is turned off', () => {
      it('unchecks the checkbox', async () => {
        await wrapper.setProps({ experimentFeaturesEnabled: false });

        expect(findCheckbox().props('checked')).toBe(false);
      });
    });
  });

  describe('value to save', () => {
    const clickCheckbox = async (values) => {
      for (const value of values) {
        findCheckbox().vm.$emit('change', value);
        // eslint-disable-next-line no-await-in-loop
        await nextTick();
      }
    };
    const lastEmitted = () => wrapper.emitted('change')?.at(-1)[0] ?? null;

    describe.each`
      autoModelRoutingEnabled | turnedOnInForm | values           | expected
      ${null}                 | ${false}       | ${[true]}        | ${true}
      ${null}                 | ${false}       | ${[true, false]} | ${null}
      ${null}                 | ${true}        | ${[false]}       | ${false}
      ${null}                 | ${true}        | ${[false, true]} | ${null}
      ${true}                 | ${false}       | ${[false]}       | ${false}
      ${true}                 | ${false}       | ${[false, true]} | ${null}
      ${false}                | ${false}       | ${[true]}        | ${true}
      ${false}                | ${false}       | ${[true, false]} | ${null}
    `(
      'when Auto is saved as $autoModelRoutingEnabled, Feature preview is turned on in the form: $turnedOnInForm, and the checkbox changes to $values',
      ({ autoModelRoutingEnabled, turnedOnInForm, values, expected }) => {
        beforeEach(async () => {
          createComponent({ autoModelRoutingEnabled, experimentFeaturesEnabled: !turnedOnInForm });
          if (turnedOnInForm) await wrapper.setProps({ experimentFeaturesEnabled: true });

          await clickCheckbox(values);
        });

        it(`emits ${expected}`, () => {
          expect(lastEmitted()).toBe(expected);
        });
      },
    );

    describe('when Feature preview is turned off again after a change', () => {
      beforeEach(() => {
        createComponent({ autoModelRoutingEnabled: null, experimentFeaturesEnabled: false });
      });

      it('emits null', async () => {
        await wrapper.setProps({ experimentFeaturesEnabled: true });
        await clickCheckbox([false]);

        await wrapper.setProps({ experimentFeaturesEnabled: false });

        expect(wrapper.emitted('change')).toEqual([[false], [null]]);
      });
    });

    describe('when Feature preview is turned on in the form and the checkbox does not change', () => {
      beforeEach(() => {
        createComponent({ autoModelRoutingEnabled: null, experimentFeaturesEnabled: false });
      });

      it('emits nothing', async () => {
        await wrapper.setProps({ experimentFeaturesEnabled: true });

        expect(wrapper.emitted('change')).toBeUndefined();
      });
    });

    describe('when Feature preview is turned off after a change', () => {
      beforeEach(() => {
        createComponent({ autoModelRoutingEnabled: null, experimentFeaturesEnabled: true });
      });

      it('emits null', async () => {
        await clickCheckbox([true]);

        await wrapper.setProps({ experimentFeaturesEnabled: false });

        expect(wrapper.emitted('change')).toEqual([[true], [null]]);
      });
    });

    describe('when Feature preview is saved as on and turned off and on again in the form', () => {
      const toggleFeaturePreview = async () => {
        await wrapper.setProps({ experimentFeaturesEnabled: false });
        await wrapper.setProps({ experimentFeaturesEnabled: true });
      };

      describe('when Auto was never set', () => {
        beforeEach(() => {
          createComponent({ autoModelRoutingEnabled: null });
        });

        it('emits true', async () => {
          await toggleFeaturePreview();

          expect(wrapper.emitted('change')).toEqual([[true]]);
        });
      });

      describe('when Auto was never set and the checkbox is unchecked', () => {
        beforeEach(() => {
          createComponent({ autoModelRoutingEnabled: null });
        });

        it('emits null', async () => {
          await toggleFeaturePreview();

          await clickCheckbox([false]);

          expect(lastEmitted()).toBe(null);
        });
      });

      describe('when the checkbox was checked and unchecked before', () => {
        beforeEach(() => {
          createComponent({ autoModelRoutingEnabled: null });
        });

        it('checks Auto', async () => {
          await clickCheckbox([true, false]);

          await toggleFeaturePreview();

          expect(findCheckbox().props('checked')).toBe(true);
          expect(lastEmitted()).toBe(true);
        });
      });

      describe('when it was unchecked after Feature preview checked it', () => {
        beforeEach(() => {
          createComponent({ autoModelRoutingEnabled: null });
        });

        it('keeps Auto unchecked', async () => {
          await toggleFeaturePreview();
          await clickCheckbox([false]);

          await toggleFeaturePreview();

          expect(findCheckbox().props('checked')).toBe(false);
          expect(lastEmitted()).toBe(null);
        });
      });

      describe.each([true, false])('when Auto is saved as %s', (saved) => {
        beforeEach(async () => {
          createComponent({ autoModelRoutingEnabled: saved });

          await toggleFeaturePreview();
        });

        it('emits nothing', () => {
          expect(wrapper.emitted('change')).toBeUndefined();
        });
      });
    });
  });
});
