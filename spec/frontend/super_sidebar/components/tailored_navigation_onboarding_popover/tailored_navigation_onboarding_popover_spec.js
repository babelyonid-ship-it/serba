import { GlFormRadioGroup, GlPopover } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import TailoredNavigationOnboardingPopover from '~/super_sidebar/components/tailored_navigation_onboarding_popover/tailored_navigation_onboarding_popover.vue';

describe('TailoredNavigationOnboardingPopover', () => {
  let wrapper;

  const createComponent = ({ props = {}, panelType = 'project', attachTo } = {}) => {
    wrapper = mountExtended(TailoredNavigationOnboardingPopover, {
      attachTo,
      provide: { panelType },
      propsData: {
        navMode: 'compact',
        ...props,
      },
      stubs: {
        GlPopover: stubComponent(GlPopover, {
          template: '<div><slot name="title"></slot><slot></slot></div>',
        }),
      },
    });
  };

  const findPopover = () => wrapper.findComponent(GlPopover);
  const findStepLabel = () => wrapper.findByTestId('onboarding-step-label');
  const findNext = () => wrapper.findByTestId('onboarding-next');
  const findBack = () => wrapper.findByTestId('onboarding-back');
  const findDone = () => wrapper.findByTestId('onboarding-done');
  const findBody = () => wrapper.find('p');
  const findIllustration = () => wrapper.findByTestId('onboarding-illustration');
  const findNavModeRadios = () =>
    wrapper.findByTestId('onboarding-nav-mode').findAll('input[type="radio"]');
  const findNavModeLabels = () =>
    wrapper
      .findByTestId('onboarding-nav-mode')
      .findAll('label')
      .wrappers.map((label) => label.text());
  const findCheckedStates = () =>
    findNavModeRadios().wrappers.map((radio) => radio.element.checked);

  describe('popover', () => {
    it('anchors the first step to the sidebar preferences toggle', () => {
      createComponent();

      expect(findPopover().props()).toMatchObject({
        target: 'super-sidebar-preferences-toggle',
        title: 'Tailor your sidebar experience',
      });
    });

    // The sidebar's scroll area is too narrow for placement="right", so the default
    // scrollParent boundary would flip the popover over the sidebar.
    it('is bounded by the viewport', () => {
      createComponent();

      expect(findPopover().props('boundary')).toBe('viewport');
    });

    describe('when the close button is clicked', () => {
      beforeEach(() => {
        createComponent();
        findPopover().vm.$emit('close-button-clicked');
      });

      it('emits close', () => {
        expect(wrapper.emitted('close')).toHaveLength(1);
      });
    });

    describe('when not visible', () => {
      beforeEach(() => {
        createComponent({ props: { visible: false } });
      });

      it('does not render the popover', () => {
        expect(findPopover().exists()).toBe(false);
      });
    });

    describe('when the catalog layout changes', () => {
      let popover;
      beforeEach(async () => {
        createComponent();
        popover = findPopover().vm;
        await wrapper.setProps({ catalogLayoutKey: '21' });
      });

      it('does not remount the first step', () => {
        expect(findPopover().vm).toBe(popover);
      });
    });

    describe('when hidden and shown again', () => {
      beforeEach(async () => {
        createComponent();
        await findNext().trigger('click');
        await wrapper.setProps({ visible: false });
        await wrapper.setProps({ visible: true });
      });

      it('keeps the current step', () => {
        expect(findStepLabel().text()).toBe('Step 2 of 2');
      });
    });
  });

  describe('keyboard and focus', () => {
    // Mirrors the real popover element, which BootstrapVue makes focusable with tabindex="-1".
    const showPopover = (element = wrapper.element) => {
      element.setAttribute('tabindex', '-1');
      findPopover().vm.$emit('shown', { relatedTarget: element });
    };
    const pressKey = (key, element = wrapper.element, options = {}) => {
      const event = new KeyboardEvent('keydown', {
        key,
        bubbles: true,
        cancelable: true,
        ...options,
      });
      element.dispatchEvent(event);
      return event;
    };

    beforeEach(() => {
      createComponent({ attachTo: document.body });
    });

    describe('when the popover is shown', () => {
      it('moves focus to the popover', () => {
        showPopover();

        expect(document.activeElement).toBe(wrapper.element);
      });

      describe('while focus is on the autofocused top bar landmark', () => {
        let header;

        beforeEach(() => {
          header = document.createElement('header');
          header.tabIndex = 0;
          header.setAttribute('autofocus', '');
          document.body.appendChild(header);
          header.focus();
          showPopover();
        });

        afterEach(() => {
          header.remove();
        });

        it('moves focus into the popover', () => {
          expect(document.activeElement).toBe(wrapper.element);
        });
      });

      describe.each`
        tag        | autofocus | description
        ${'input'} | ${false}  | ${'typing in a field'}
        ${'input'} | ${true}   | ${'typing in an autofocused field'}
        ${'a'}     | ${false}  | ${'on a link the user tabbed to'}
      `('while focus is $description', ({ tag, autofocus }) => {
        let element;

        beforeEach(() => {
          element = document.createElement(tag);
          if (autofocus) element.setAttribute('autofocus', '');
          element.tabIndex = 0;
          document.body.appendChild(element);
          element.focus();
          showPopover();
        });

        afterEach(() => {
          element.remove();
        });

        it('leaves focus where it is', () => {
          expect(document.activeElement).toBe(element);
        });

        describe('when the user goes to the next step', () => {
          beforeEach(async () => {
            await findNext().trigger('click');
            showPopover();
          });

          it('still moves focus into the popover', () => {
            expect(document.activeElement).toBe(wrapper.element);
          });
        });
      });
    });

    describe('when the popover is hidden and shown again on the same step', () => {
      let otherElement;

      beforeEach(async () => {
        showPopover();
        otherElement = document.createElement('button');
        document.body.appendChild(otherElement);
        otherElement.focus();

        await wrapper.setProps({ visible: false });
        await wrapper.setProps({ visible: true });
        showPopover();
      });

      afterEach(() => {
        otherElement.remove();
      });

      it('leaves focus where it is', () => {
        expect(document.activeElement).toBe(otherElement);
      });
    });

    describe('when a key is pressed inside the popover', () => {
      beforeEach(() => {
        showPopover();
      });

      it('emits close for Escape', () => {
        pressKey('Escape');

        expect(wrapper.emitted('close')).toHaveLength(1);
      });

      it('ignores other keys', () => {
        pressKey('Enter');

        expect(wrapper.emitted('close')).toBeUndefined();
      });

      describe('after the component is destroyed', () => {
        it('no longer emits close for Escape', () => {
          const { element } = wrapper;
          wrapper.destroy();

          pressKey('Escape', element);

          expect(wrapper.emitted('close')).toBeUndefined();
        });
      });
    });

    describe('when the popover is shown again for the next step', () => {
      let previousElement;
      let nextElement;

      beforeEach(async () => {
        previousElement = document.createElement('div');
        nextElement = document.createElement('div');
        document.body.append(previousElement, nextElement);

        showPopover(previousElement);
        await findNext().trigger('click');
        showPopover(nextElement);
      });

      afterEach(() => {
        previousElement.remove();
        nextElement.remove();
      });

      it('focuses the new popover', () => {
        expect(document.activeElement).toBe(nextElement);
      });

      it('only listens for Escape on the new popover', () => {
        pressKey('Escape', previousElement);

        expect(wrapper.emitted('close')).toBeUndefined();

        pressKey('Escape', nextElement);

        expect(wrapper.emitted('close')).toHaveLength(1);
      });
    });

    describe('when the popover closes', () => {
      let anchors;

      beforeEach(() => {
        anchors = ['super-sidebar-preferences-toggle', 'super-sidebar-feature-library-trigger'].map(
          (id) => {
            const anchor = document.createElement('button');
            anchor.id = id;
            document.body.appendChild(anchor);
            return anchor;
          },
        );
        showPopover();
      });

      afterEach(() => {
        anchors.forEach((anchor) => anchor.remove());
      });

      it.each`
        description                | close
        ${'with Escape'}           | ${() => pressKey('Escape')}
        ${'with the close button'} | ${() => findPopover().vm.$emit('close-button-clicked')}
      `('returns focus to the step anchor $description', ({ close }) => {
        close();

        expect(document.activeElement).toBe(anchors[0]);
        expect(wrapper.emitted('close')).toHaveLength(1);
      });

      describe('when Done is clicked', () => {
        beforeEach(async () => {
          await findNext().trigger('click');
          await findDone().trigger('click');
        });

        it('returns focus to the Feature catalog item', () => {
          expect(document.activeElement).toBe(anchors[1]);
          expect(wrapper.emitted('close')).toHaveLength(1);
        });
      });
    });

    describe('as a dialog', () => {
      let anchor;

      beforeEach(() => {
        anchor = document.createElement('button');
        anchor.id = 'super-sidebar-preferences-toggle';
        wrapper.element.id = 'popover-1';
        anchor.setAttribute('aria-describedby', 'hint-1 popover-1');
        document.body.appendChild(anchor);
        showPopover();
      });

      afterEach(() => {
        anchor.remove();
      });

      it('is a dialog named by its title', () => {
        const titleId = wrapper.element.getAttribute('aria-labelledby');

        expect(wrapper.element.getAttribute('role')).toBe('dialog');
        expect(document.getElementById(titleId).textContent).toBe('Tailor your sidebar experience');
      });

      it('no longer describes its anchor, keeping other descriptions', () => {
        expect(anchor.getAttribute('aria-describedby')).toBe('hint-1');
      });
    });

    describe('Tab order', () => {
      let anchor;
      let catalogAnchor;
      let afterAnchor;

      const addButton = (id) => {
        const button = document.createElement('button');
        if (id) button.id = id;
        document.body.appendChild(button);
        return button;
      };

      beforeEach(() => {
        anchor = addButton('super-sidebar-preferences-toggle');
        afterAnchor = addButton();
        catalogAnchor = addButton('super-sidebar-feature-library-trigger');
        showPopover();
      });

      afterEach(() => {
        [anchor, afterAnchor, catalogAnchor].forEach((button) => button.remove());
      });

      it('moves Tab from the anchor into the popover', () => {
        const event = pressKey('Tab', anchor);

        expect(event.defaultPrevented).toBe(true);
        expect(document.activeElement).toBe(wrapper.element);
      });

      it.each`
        description             | findStart
        ${'the popover itself'} | ${() => wrapper.element}
        ${'its first control'}  | ${() => findNavModeRadios().at(0).element}
      `('moves Shift+Tab from $description back to the anchor', ({ findStart }) => {
        const event = pressKey('Tab', findStart(), { shiftKey: true });

        expect(event.defaultPrevented).toBe(true);
        expect(document.activeElement).toBe(anchor);
      });

      it('moves Tab from the last button to whatever follows the anchor', () => {
        const event = pressKey('Tab', findNext().element);

        expect(event.defaultPrevented).toBe(true);
        expect(document.activeElement).toBe(afterAnchor);
      });

      it('moves Shift+Tab from whatever follows the anchor to the last button', () => {
        const event = pressKey('Tab', afterAnchor, { shiftKey: true });

        expect(event.defaultPrevented).toBe(true);
        expect(document.activeElement).toBe(findNext().element);
      });

      it('leaves Tab between the popover controls to the browser', () => {
        const event = pressKey('Tab', findNavModeRadios().at(0).element);

        expect(event.defaultPrevented).toBe(false);
      });

      describe('when nothing follows the anchor', () => {
        let event;
        beforeEach(() => {
          afterAnchor.remove();
          catalogAnchor.remove();
          event = pressKey('Tab', findNext().element);
        });

        it('leaves Tab from the last button to the browser', () => {
          expect(event.defaultPrevented).toBe(false);
        });
      });

      it('leaves Tab on the anchor to the browser once the popover is hidden', async () => {
        await wrapper.setProps({ visible: false });

        const event = pressKey('Tab', anchor);

        expect(event.defaultPrevented).toBe(false);
      });

      describe('when the popover is shown after being hidden', () => {
        beforeEach(async () => {
          await wrapper.setProps({ visible: false });
          await wrapper.setProps({ visible: true });
          showPopover();
        });

        it('follows the anchor again', () => {
          expect(pressKey('Tab', anchor).defaultPrevented).toBe(true);
        });
      });

      it('stops following the anchor once destroyed', () => {
        wrapper.destroy();

        expect(pressKey('Tab', anchor).defaultPrevented).toBe(false);
      });

      describe('on the next step', () => {
        let nextElement;

        beforeEach(async () => {
          nextElement = document.createElement('div');
          document.body.appendChild(nextElement);
          await findNext().trigger('click');
          showPopover(nextElement);
        });

        afterEach(() => {
          nextElement.remove();
        });

        it('follows the new anchor instead of the previous one', () => {
          expect(pressKey('Tab', anchor).defaultPrevented).toBe(false);

          const event = pressKey('Tab', catalogAnchor);

          expect(event.defaultPrevented).toBe(true);
          expect(document.activeElement).toBe(nextElement);
        });
      });
    });

    it('announces step changes politely', () => {
      expect(findStepLabel().attributes('aria-live')).toBe('polite');
    });
  });

  describe('step navigation', () => {
    beforeEach(() => {
      createComponent();
    });

    it('starts on the first step with only a Next button', () => {
      expect(findStepLabel().text()).toBe('Step 1 of 2');
      expect(findBack().exists()).toBe(false);
      expect(findNext().exists()).toBe(true);
      expect(findDone().exists()).toBe(false);
    });

    it('moves forward and back between steps, reporting the catalog step', async () => {
      await findNext().trigger('click');

      expect(findStepLabel().text()).toBe('Step 2 of 2');
      expect(wrapper.emitted('catalog-step')).toEqual([[true]]);

      await findBack().trigger('click');

      expect(findStepLabel().text()).toBe('Step 1 of 2');
      expect(wrapper.emitted('catalog-step')).toEqual([[true], [false]]);
    });
  });

  describe('illustration', () => {
    it.each`
      step | file
      ${1} | ${'onboarding-sidebar-layout.svg'}
      ${2} | ${'onboarding-pin-features.svg'}
    `('shows $file on step $step', async ({ step, file }) => {
      createComponent();
      if (step === 2) await findNext().trigger('click');

      expect(findIllustration().text()).toBe(`file-mock-${file}`);
      expect(findIllustration().attributes('aria-hidden')).toBe('true');
    });
  });

  describe('layout step', () => {
    const { bindInternalEventDocument } = useMockInternalEventsTracking();

    beforeEach(() => {
      createComponent({ panelType: 'group' });
    });

    it('introduces pins', () => {
      expect(findBody().text()).toBe(
        'Your sidebar is built around your pins. Choose how much of the sidebar to show.',
      );
    });

    it('renders the two layouts as radios in a labelled fieldset, with the current one checked', () => {
      expect(findNavModeLabels()).toEqual(['Compact', 'Full']);
      expect(findCheckedStates()).toEqual([true, false]);
      expect(wrapper.find('fieldset legend').text()).toBe('Layout');
    });

    describe('when another layout is picked', () => {
      let trackEventSpy;

      beforeEach(async () => {
        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));
        await findNavModeRadios().at(1).setChecked();
      });

      it('emits nav-mode-change and tracks the choice', () => {
        expect(wrapper.emitted('nav-mode-change')).toEqual([['all_categories']]);
        expect(trackEventSpy).toHaveBeenCalledWith(
          'select_sidebar_navigation_mode_in_sidebar_preferences',
          { label: 'group', property: 'all_categories' },
          undefined,
        );
      });
    });

    describe('when the layout changes while the popover is open', () => {
      beforeEach(async () => {
        await wrapper.setProps({ navMode: 'all_categories' });
      });

      it('checks the new layout', () => {
        expect(findCheckedStates()).toEqual([false, true]);
      });
    });

    describe('when the current layout is picked again', () => {
      it('does not emit or track', async () => {
        const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

        await wrapper.findComponent(GlFormRadioGroup).vm.$emit('change', 'compact');

        expect(wrapper.emitted('nav-mode-change')).toBeUndefined();
        expect(trackEventSpy).not.toHaveBeenCalled();
      });
    });
  });

  describe('feature catalog step', () => {
    beforeEach(async () => {
      createComponent();
      await findNext().trigger('click');
    });

    it('anchors to the feature catalog item and points the user at it', () => {
      expect(findPopover().props()).toMatchObject({
        target: 'super-sidebar-feature-library-trigger',
        title: 'Pin your features',
      });
      expect(findBody().text()).toBe(
        'Explore and pin more features at any time from the feature catalog.',
      );
    });

    describe('when the catalog layout changes', () => {
      // The popover doesn't follow its target when the layout shifts, so it remounts instead.
      let popover;
      beforeEach(async () => {
        popover = findPopover().vm;
        await wrapper.setProps({ catalogLayoutKey: '21' });
      });

      it('remounts the popover', () => {
        expect(findPopover().vm).not.toBe(popover);
        expect(findStepLabel().text()).toBe('Step 2 of 2');
      });
    });

    it('replaces Next with Done', () => {
      expect(findNext().exists()).toBe(false);
      expect(findDone().exists()).toBe(true);
    });

    describe('when Done is clicked', () => {
      beforeEach(async () => {
        await findDone().trigger('click');
      });

      it('emits close', () => {
        expect(wrapper.emitted('close')).toHaveLength(1);
      });
    });
  });
});
