import { nextTick } from 'vue';
import { GlLoadingIcon, GlIntersectionObserver } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { useMockResizeObserver } from 'helpers/mock_dom_observer';
import waitForPromises from 'helpers/wait_for_promises';
import BaseLayout from '~/vue_shared/components/base_layout.vue';
import PageHeading from '~/vue_shared/components/page_heading.vue';

describe('BaseLayout', () => {
  let wrapper;

  const createComponent = (props = {}, slots = {}) => {
    wrapper = mountExtended(BaseLayout, {
      propsData: props,
      slots,
    });
  };

  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findPageHeading = () => wrapper.findComponent(PageHeading);
  const findHeading = () => wrapper.findByTestId('page-heading');
  const findDescription = () => wrapper.findByTestId('page-heading-description');
  const findActions = () => wrapper.findByTestId('page-heading-actions');
  const findAlerts = () => wrapper.findByTestId('base-layout-alerts');
  const findContent = () => wrapper.findByTestId('base-layout-content');
  const findStickyHeader = () => wrapper.findByTestId('base-layout-sticky-header');
  const findIntersectionObserver = () => wrapper.findComponent(GlIntersectionObserver);

  describe('PageHeading', () => {
    describe('heading', () => {
      describe('when heading prop is provided', () => {
        beforeEach(() => {
          createComponent({ heading: 'Test Heading' });
        });

        it('renders the page heading', () => {
          expect(findPageHeading().exists()).toBe(true);
          expect(findPageHeading().props('heading')).toBe('Test Heading');
        });
      });

      describe('when heading slot is provided', () => {
        beforeEach(() => {
          createComponent({}, { heading: 'Custom Heading' });
        });

        it('renders the heading', () => {
          expect(findHeading().exists()).toBe(true);
        });
      });

      it('renders actions inline with the heading', () => {
        createComponent({ heading: 'Test Heading' });
        expect(findPageHeading().props('inlineActions')).toBe(true);
      });
    });

    describe('description', () => {
      describe('when the description prop is provided', () => {
        beforeEach(() => {
          createComponent({ heading: 'Test Heading', description: 'Test description' });
        });

        it('renders description', () => {
          expect(findDescription().exists()).toBe(true);
        });
      });

      describe('when the description slot is provided', () => {
        beforeEach(() => {
          createComponent({ heading: 'Test Heading' }, { description: 'Test description' });
        });

        it('renders description', () => {
          expect(findDescription().exists()).toBe(true);
        });
      });

      describe('when no description prop or slot is provided', () => {
        beforeEach(() => {
          createComponent({ heading: 'Test Heading' });
        });

        it('does not render the description', () => {
          expect(findDescription().exists()).toBe(false);
        });
      });
    });

    describe('actions', () => {
      describe('when the actions slot is provided', () => {
        beforeEach(() => {
          createComponent({ heading: 'Test Heading' }, { actions: 'Test action' });
        });

        it('renders actions', () => {
          expect(findActions().exists()).toBe(true);
        });
      });

      describe('when no actions slot is provided', () => {
        beforeEach(() => {
          createComponent({ heading: 'Test Heading' });
        });

        it('does not render the actions', () => {
          expect(findActions().exists()).toBe(false);
        });
      });
    });
  });

  describe('headingTag', () => {
    it('defaults to null', () => {
      createComponent();
      expect(findPageHeading().props('headingTag')).toBeNull();
    });

    it('passes headingTag prop to PageHeading', () => {
      createComponent({ headingTag: 'h2' });
      expect(findPageHeading().props('headingTag')).toBe('h2');
    });
  });

  describe('pageHeadingSrOnly', () => {
    it('does not apply gl-sr-only class by default', () => {
      createComponent({ heading: 'Test Heading' });
      expect(findPageHeading().classes()).not.toContain('gl-sr-only');
    });

    describe('when pageHeadingSrOnly is true', () => {
      beforeEach(() => {
        createComponent({ heading: 'Test Heading', pageHeadingSrOnly: true });
      });

      it('applies gl-sr-only class', () => {
        expect(findPageHeading().classes()).toContain('gl-sr-only');
      });
    });
  });

  describe('hidePageHeading', () => {
    it('renders PageHeading by default', () => {
      createComponent({ heading: 'Test Heading' });
      expect(findPageHeading().exists()).toBe(true);
    });

    describe('when hidePageHeading is true', () => {
      beforeEach(() => {
        createComponent({ heading: 'Test Heading', hidePageHeading: true });
      });

      it('does not render PageHeading', () => {
        expect(findPageHeading().exists()).toBe(false);
        expect(findHeading().exists()).toBe(false);
      });
    });
  });

  describe('loading', () => {
    const findSkeleton = () => wrapper.findByTestId('base-layout-skeleton');
    const findSkeletonContent = () => wrapper.findByTestId('base-layout-skeleton-content');
    const findHeadingSkeleton = () => wrapper.findByTestId('base-layout-heading-skeleton');

    it('does not render a loading state by default', () => {
      createComponent({ heading: 'Test Heading' });
      expect(findLoadingIcon().exists()).toBe(false);
      expect(findSkeleton().exists()).toBe(false);
      expect(findHeadingSkeleton().exists()).toBe(false);
    });

    describe('when loading prop is true', () => {
      beforeEach(() => {
        createComponent({ heading: 'Test Heading', loading: true });
      });

      it('renders the content skeleton', () => {
        expect(findSkeleton().attributes('role')).toBe('status');
        expect(findSkeleton().text()).toBe('Loading');
        expect(findSkeletonContent().exists()).toBe(true);
        expect(findLoadingIcon().exists()).toBe(false);
      });
    });

    describe('when loading with a default slot', () => {
      beforeEach(() => {
        createComponent(
          { heading: 'Test Heading', loading: true },
          { default: '<div>Content</div>' },
        );
      });

      it('does not render content slot', () => {
        expect(findSkeleton().exists()).toBe(true);
        expect(findContent().text()).not.toContain('Content');
      });
    });

    describe('when not loading with a default slot', () => {
      beforeEach(() => {
        createComponent(
          { heading: 'Test Heading', loading: false },
          { default: '<div>Content</div>' },
        );
      });

      it('renders content slot', () => {
        expect(findSkeleton().exists()).toBe(false);
        expect(findContent().text()).toContain('Content');
      });
    });

    it('renders the loading-skeleton slot instead of the default skeleton', () => {
      createComponent({ loading: true }, { 'loading-skeleton': '<div>Custom skeleton</div>' });
      expect(findSkeleton().text()).toContain('Custom skeleton');
      expect(findSkeletonContent().exists()).toBe(false);
    });

    describe('heading skeleton', () => {
      it('keeps the heading-wrapper slot', () => {
        createComponent({ loading: true }, { 'heading-wrapper': '<div>Wrapper</div>' });
        expect(findHeadingSkeleton().exists()).toBe(false);
        expect(wrapper.text()).toContain('Wrapper');
      });

      describe('when not loading', () => {
        beforeEach(() => {
          createComponent({}, { 'heading-wrapper': '<div>Wrapper</div>' });
        });

        it('renders the heading-wrapper slot', () => {
          expect(findHeadingSkeleton().exists()).toBe(false);
          expect(wrapper.text()).toContain('Wrapper');
        });
      });

      describe('when loading with an empty heading', () => {
        beforeEach(() => {
          createComponent({ loading: true });
        });

        it('renders the heading skeleton', () => {
          expect(findHeadingSkeleton().exists()).toBe(true);
          expect(findHeading().exists()).toBe(false);
        });
      });

      it('keeps the heading slot', () => {
        createComponent({ loading: true }, { heading: 'Slot heading' });
        expect(findHeadingSkeleton().exists()).toBe(false);
        expect(wrapper.text()).toContain('Slot heading');
      });

      it('keeps the heading prop', () => {
        createComponent({ loading: true, heading: 'Test Heading' });
        expect(findHeadingSkeleton().exists()).toBe(false);
        expect(findHeading().text()).toBe('Test Heading');
      });

      describe('when not loading with a heading prop', () => {
        beforeEach(() => {
          createComponent({ heading: 'Test Heading' });
        });

        it('renders the heading prop', () => {
          expect(findHeadingSkeleton().exists()).toBe(false);
          expect(findHeading().text()).toBe('Test Heading');
        });
      });
    });

    describe('description skeleton', () => {
      const findDescriptionSkeleton = () =>
        wrapper.findByTestId('base-layout-description-skeleton');

      describe('when loading with an empty description', () => {
        beforeEach(() => {
          createComponent({ loading: true });
        });

        it('renders the description skeleton', () => {
          expect(findDescriptionSkeleton().exists()).toBe(true);
        });
      });

      describe('when not loading', () => {
        beforeEach(() => {
          createComponent();
        });

        it('does not render the description skeleton', () => {
          expect(findDescriptionSkeleton().exists()).toBe(false);
        });
      });

      it('keeps the description slot', () => {
        createComponent({ loading: true }, { description: 'Slot description' });
        expect(findDescriptionSkeleton().exists()).toBe(false);
        expect(wrapper.text()).toContain('Slot description');
      });

      it('keeps the description prop', () => {
        createComponent({ loading: true, description: 'Description' });
        expect(findDescriptionSkeleton().exists()).toBe(false);
        expect(wrapper.text()).toContain('Description');
      });

      describe('when not loading with a description slot', () => {
        beforeEach(() => {
          createComponent({}, { description: 'Slot description' });
        });

        it('renders the description slot', () => {
          expect(findDescriptionSkeleton().exists()).toBe(false);
          expect(findDescription().text()).toBe('Slot description');
        });
      });

      describe('when a custom loading slot is used', () => {
        beforeEach(() => {
          createComponent({ loading: true }, { loading: 'Custom loading' });
        });

        it('does not render the description skeleton', () => {
          expect(findDescriptionSkeleton().exists()).toBe(false);
        });
      });
    });

    describe('when a custom loading slot is provided', () => {
      beforeEach(() => {
        createComponent({ loading: true }, { loading: '<div>Custom loading</div>' });
      });

      it('renders only the loading slot', () => {
        expect(findContent().text()).toBe('Custom loading');
        expect(findSkeleton().exists()).toBe(false);
        expect(findHeadingSkeleton().exists()).toBe(false);
        expect(findLoadingIcon().exists()).toBe(false);
      });
    });
  });

  describe('slots', () => {
    describe('alerts', () => {
      describe('when the alerts slot is provided', () => {
        beforeEach(() => {
          createComponent({}, { alerts: '<div>Alerts slot content</div>' });
        });

        it('renders alerts container', () => {
          expect(findAlerts().text()).toContain('Alerts slot content');
        });
      });

      describe('when no alerts slot is provided', () => {
        beforeEach(() => {
          createComponent({ heading: 'Test Heading' });
        });

        it('does not render the alerts container', () => {
          expect(findAlerts().exists()).toBe(false);
        });
      });
    });

    describe('default', () => {
      describe('when default slot is provided', () => {
        beforeEach(() => {
          createComponent({}, { default: '<div>Content</div>' });
        });

        it('renders body', () => {
          expect(findContent().exists()).toBe(true);
        });
      });
    });
  });

  describe('stickyHeader', () => {
    it('does not render the sticky header by default', () => {
      createComponent({ heading: 'Test Heading' });
      expect(findStickyHeader().exists()).toBe(false);
    });

    describe('sticky header fallback', () => {
      describe('when the sticky-header slot is provided', () => {
        beforeEach(async () => {
          createComponent(
            { heading: 'Test Heading' },
            { 'sticky-header': '<span>Custom sticky header</span>' },
          );
          await nextTick();
        });

        it('renders the sticky-header slot', () => {
          expect(findStickyHeader().text()).toBe('Custom sticky header');
        });
      });
    });

    it('adds the js hook class used to offset scrolling', () => {
      createComponent({ heading: 'Test Heading' }, { 'sticky-header': '<span>Sticky</span>' });
      expect(findStickyHeader().classes()).toContain('js-base-layout-sticky-header');
    });

    describe('animateStickyHeader', () => {
      it('animates the sticky header by default', () => {
        createComponent({ heading: 'Test Heading' }, { 'sticky-header': '<span>Sticky</span>' });
        expect(findStickyHeader().classes()).not.toContain(
          'gl-base-layout-sticky-header-no-animation',
        );
      });

      describe('when animateStickyHeader is false', () => {
        beforeEach(() => {
          createComponent(
            { heading: 'Test Heading', animateStickyHeader: false },
            { 'sticky-header': '<span>Sticky</span>' },
          );
        });

        it('disables the animation', () => {
          expect(findStickyHeader().classes()).toContain(
            'gl-base-layout-sticky-header-no-animation',
          );
        });
      });
    });

    describe('intersection observer options', () => {
      const STICKY_HEIGHT = 48;
      const PADDING_BOTTOM = 12;

      const { trigger: triggerResize } = useMockResizeObserver();

      // The header should stick once the heading scrolls behind the sticky header's
      // content height (its box minus the bottom padding spacer).
      const expectedRootMargin = `-${STICKY_HEIGHT - PADDING_BOTTOM}px 0px 0px 0px`;

      beforeEach(() => {
        // offsetHeight/getComputedStyle are read in mounted(), so stub before mount.
        jest.spyOn(HTMLElement.prototype, 'offsetHeight', 'get').mockReturnValue(STICKY_HEIGHT);
        jest
          .spyOn(window, 'getComputedStyle')
          .mockReturnValue({ paddingBottom: `${PADDING_BOTTOM}px` });
      });

      it('observes against the panel scroll container with a sticky-header rootMargin', async () => {
        const scrollContainer = document.createElement('div');
        scrollContainer.className = 'panel-content-inner';
        const mountPoint = document.createElement('div');
        scrollContainer.appendChild(mountPoint);
        document.body.appendChild(scrollContainer);

        wrapper = mountExtended(BaseLayout, {
          propsData: { heading: 'Test Heading' },
          slots: { 'sticky-header': '<span>Sticky</span>' },
          attachTo: mountPoint,
        });
        await nextTick();

        expect(findIntersectionObserver().props('options')).toEqual({
          root: scrollContainer,
          rootMargin: expectedRootMargin,
        });

        scrollContainer.remove();
      });

      it('falls back to the viewport root with a sticky-header rootMargin outside a panel', async () => {
        createComponent({ heading: 'Test Heading' }, { 'sticky-header': '<span>Sticky</span>' });
        await nextTick();

        expect(findIntersectionObserver().props('options')).toEqual({
          rootMargin: expectedRootMargin,
        });
      });

      describe('when the sticky header resizes', () => {
        const newHeight = 80;

        beforeEach(async () => {
          jest.useFakeTimers();
          createComponent({ heading: 'Test Heading' }, { 'sticky-header': '<span>Sticky</span>' });
          await nextTick();

          jest.spyOn(HTMLElement.prototype, 'offsetHeight', 'get').mockReturnValue(newHeight);

          triggerResize(findStickyHeader().element, { entry: { contentRect: {} } });
          jest.runOnlyPendingTimers();
          await waitForPromises();
          await nextTick();
        });

        afterEach(() => {
          jest.useRealTimers();
        });

        it('recomputes the rootMargin', () => {
          expect(findIntersectionObserver().props('options')).toEqual({
            rootMargin: `-${newHeight - PADDING_BOTTOM}px 0px 0px 0px`,
          });
        });
      });
    });

    describe('header height CSS variable', () => {
      const HEIGHT = 64;
      const LIVE_VAR = '--layout-sticky-header-height';
      const getVar = (name) => document.documentElement.style.getPropertyValue(name).trim();

      const mountWithStickyHeader = async () => {
        createComponent({ heading: 'Test Heading' }, { 'sticky-header': '<span>Sticky</span>' });
        // The observer (and its sticky-header slot) render once the root is resolved.
        await nextTick();
        jest.spyOn(findStickyHeader().element, 'offsetHeight', 'get').mockReturnValue(HEIGHT);
      };

      afterEach(() => {
        document.documentElement.style.removeProperty(LIVE_VAR);
      });

      describe('when the header sticks', () => {
        beforeEach(async () => {
          await mountWithStickyHeader();

          findIntersectionObserver().vm.$emit('disappear');
          await waitForPromises();
        });

        it('sets the live header height', () => {
          expect(getVar(LIVE_VAR)).toBe(`${HEIGHT}px`);
        });
      });

      describe('when the header hides', () => {
        beforeEach(async () => {
          await mountWithStickyHeader();

          findIntersectionObserver().vm.$emit('disappear');
          await waitForPromises();
          findIntersectionObserver().vm.$emit('appear');
          await waitForPromises();
        });

        it('removes the live var', () => {
          expect(getVar(LIVE_VAR)).toBe('');
        });
      });

      it('emits sticky-change after the live var is set and after it is removed', async () => {
        await mountWithStickyHeader();

        findIntersectionObserver().vm.$emit('disappear');
        await waitForPromises();

        expect(getVar(LIVE_VAR)).toBe(`${HEIGHT}px`);
        expect(wrapper.emitted('sticky-change')).toEqual([[true]]);

        findIntersectionObserver().vm.$emit('appear');
        await waitForPromises();

        expect(wrapper.emitted('sticky-change')).toEqual([[true], [false]]);
      });
    });
  });
});
