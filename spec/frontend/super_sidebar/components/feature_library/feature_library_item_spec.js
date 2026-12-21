import { GlBadge, GlButton, GlIcon, GlLink } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { assertProps } from 'helpers/assert_props';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import FeatureLibraryItem from '~/super_sidebar/components/feature_library/feature_library_item.vue';
import { TIERS } from '~/super_sidebar/components/feature_library/constants';

const baseItem = {
  id: 'repository',
  title: 'Repository',
  description: 'Browse and manage your code',
  icon: 'code',
  category: 'code',
  tier: TIERS.FREE,
  link: '/-/repository',
};

describe('FeatureLibraryItem', () => {
  let wrapper;

  const createWrapper = ({
    item = baseItem,
    pinned = false,
    solidBackground = false,
    supportsPins = true,
    variant,
  } = {}) => {
    wrapper = mountExtended(FeatureLibraryItem, {
      propsData: { item, pinned, solidBackground, supportsPins, variant },
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
      attachTo: document.body,
    });
  };

  const findContent = () => wrapper.findByTestId('feature-library-item-content');
  const findTitle = () => wrapper.findByTestId('feature-library-item-title');
  const findTitleLink = () => wrapper.findComponent(GlLink);
  const findDescription = () => wrapper.findByTestId('feature-library-item-description');
  const findBadge = () => wrapper.findComponentByTestId('feature-library-item-badge');
  const findBadges = () => wrapper.findAllComponents(GlBadge);
  const findIcon = () => wrapper.findComponent(GlIcon);
  const findPinButton = () => wrapper.findComponent(GlButton);

  describe('variant prop', () => {
    it('rejects an unknown variant', () => {
      expect(() => assertProps(FeatureLibraryItem, { item: baseItem, variant: 'unknown' })).toThrow(
        'Invalid prop: custom validator check failed for prop "variant"',
      );
    });
  });

  describe('explore variant', () => {
    const variant = 'explore';
    const enhancedItem = {
      ...baseItem,
      docs_url: '/help/user/project/repository',
      label: { type: 'enhanced', plan: 'premium', text: 'Enhanced with Premium' },
    };

    describe('with an enhanced item', () => {
      beforeEach(() => createWrapper({ item: enhancedItem, variant }));

      it('renders the title as a stretched link that opens the docs in a new tab', () => {
        expect(findTitle().element.tagName).toBe('A');
        expect(findTitle().attributes()).toMatchObject({
          href: '/help/user/project/repository',
          target: '_blank',
          rel: 'noopener noreferrer',
          'aria-label': 'Learn more about Repository',
        });
        expect(findTitleLink().classes()).toEqual(
          expect.arrayContaining(['gl-stretched-link', '!gl-no-underline']),
        );
        expect(wrapper.findAll('a')).toHaveLength(1);
      });

      describe('when the title link is clicked', () => {
        beforeEach(async () => {
          findTitleLink().element.addEventListener('click', (e) => e.preventDefault());
          await findTitleLink().trigger('click');
        });

        it('emits learn-more with the item id', () => {
          expect(wrapper.emitted('learn-more')).toEqual([['repository']]);
          expect(wrapper.emitted('navigate')).toBeUndefined();
        });
      });

      it('does not render a pin button, though pins are supported', () => {
        expect(findPinButton().exists()).toBe(false);
      });

      it('renders the enhanced label in a tier badge', () => {
        expect(findBadge().text()).toBe('Enhanced with Premium');
        expect(findBadge().props('variant')).toBe('tier');
      });

      it('stretches the title link over the whole row, icon included', () => {
        expect(wrapper.classes()).toContain('gl-relative');
        expect(findContent().classes()).not.toContain('gl-relative');
      });

      it('moves the focus ring from the title text to the whole row', () => {
        expect(findTitleLink().classes()).toEqual(
          expect.arrayContaining([
            'focus-visible:gl-outline-none',
            'focus-visible:after:gl-rounded-xl',
            "focus-visible:after:gl-content-['']",
            'focus-visible:after:gl-focus-inset',
          ]),
        );
      });

      describe.each`
        solidBackground | hasFill
        ${false}        | ${false}
        ${true}         | ${true}
      `('when solidBackground is $solidBackground', ({ solidBackground, hasFill }) => {
        beforeEach(() => {
          createWrapper({ item: enhancedItem, variant, solidBackground });
        });

        it(`fills the tile on hover: ${hasFill}`, () => {
          expect(wrapper.classes('hover:gl-bg-default')).toBe(hasFill);
        });
      });
    });

    it.each([
      ['new', 'New with Premium'],
      ['add_on', 'Add-on'],
    ])('renders no badge for a %s label', (type, text) => {
      createWrapper({ item: { ...enhancedItem, label: { type, plan: 'premium', text } }, variant });

      expect(findBadge().exists()).toBe(false);
    });

    it('renders no tier badge', () => {
      createWrapper({ item: { ...enhancedItem, tier: TIERS.ULTIMATE }, variant });

      expect(findBadges().wrappers.map((w) => w.text())).toEqual([enhancedItem.label.text]);
    });
  });

  describe('rendering', () => {
    beforeEach(() => createWrapper());

    it('renders the icon', () => {
      expect(findIcon().props('name')).toBe('code');
    });

    it('renders the title', () => {
      expect(findTitle().text()).toBe('Repository');
    });

    it('renders the description', () => {
      expect(findDescription().text()).toBe('Browse and manage your code');
    });
  });

  describe('tier badge', () => {
    it.each([
      [TIERS.PREMIUM, 'Premium'],
      [TIERS.ULTIMATE, 'Ultimate'],
      [TIERS.ADD_ON, 'Add-on'],
    ])('renders %s as "%s"', (tier, expected) => {
      createWrapper({ item: { ...baseItem, tier } });

      expect(findBadge().text()).toBe(expected);
    });

    it.each([TIERS.FREE, undefined])('renders no badge for %s', (tier) => {
      createWrapper({ item: { ...baseItem, tier } });

      expect(findBadge().exists()).toBe(false);
    });

    describe('when the server marks the tier gated', () => {
      beforeEach(() => {
        createWrapper({ item: { ...baseItem, tier: TIERS.ULTIMATE, tierGated: true } });
      });

      it('renders the badge', () => {
        expect(findBadge().text()).toBe('Ultimate');
      });
    });

    describe.each([TIERS.PREMIUM, TIERS.ULTIMATE, TIERS.ADD_ON])(
      'when the server marks the %s tier not gated',
      (tier) => {
        beforeEach(() => {
          createWrapper({ item: { ...baseItem, tier, tierGated: false } });
        });

        it('renders no badge', () => {
          expect(findBadge().exists()).toBe(false);
        });
      },
    );
  });

  describe('hover state', () => {
    it('raises the tile with a shadow', () => {
      createWrapper();

      expect(wrapper.classes()).toContain('hover:gl-shadow-sm');
    });

    describe.each`
      solidBackground | hoverClass               | iconClass
      ${false}        | ${'hover:gl-bg-section'} | ${'gl-bg-subtle'}
      ${true}         | ${'hover:gl-bg-default'} | ${'gl-bg-default'}
    `('when solidBackground is $solidBackground', ({ solidBackground, hoverClass, iconClass }) => {
      beforeEach(() => {
        createWrapper({ solidBackground });
      });

      it(`fills the tile with ${hoverClass} on hover`, () => {
        expect(wrapper.classes()).toContain(hoverClass);
      });

      it(`fills the icon with ${iconClass}`, () => {
        const iconClasses = wrapper.findByTestId('feature-library-item-icon').classes();

        expect(iconClasses).toContain(iconClass);
        expect(iconClasses).not.toContain(solidBackground ? 'gl-bg-subtle' : 'gl-bg-default');
      });
    });
  });

  describe('description tooltip', () => {
    const findTooltipValue = () => getBinding(findContent().element, 'gl-tooltip').value;
    const hoverWithHeights = async ({ scrollHeight, clientHeight }) => {
      const el = findDescription().element;
      jest.spyOn(el, 'scrollHeight', 'get').mockReturnValue(scrollHeight);
      jest.spyOn(el, 'clientHeight', 'get').mockReturnValue(clientHeight);
      await wrapper.trigger('mouseenter');
    };

    describe.each(['default', 'explore'])('in the %s variant', (variant) => {
      describe('when the description is truncated', () => {
        beforeEach(async () => {
          createWrapper({ variant });
          await hoverWithHeights({ scrollHeight: 60, clientHeight: 40 });
        });

        it('shows the full description', () => {
          expect(findTooltipValue()).toBe(baseItem.description);
        });
      });
    });

    describe('when the description fits', () => {
      beforeEach(async () => {
        createWrapper();
        await hoverWithHeights({ scrollHeight: 40, clientHeight: 40 });
      });

      it('shows no tooltip', () => {
        expect(findTooltipValue()).toBe('');
      });
    });

    it('shows no tooltip before the row is hovered', () => {
      createWrapper();

      expect(findTooltipValue()).toBe('');
    });
  });

  describe('title navigation', () => {
    it('renders the title as a link', () => {
      createWrapper();
      expect(findTitle().element.tagName).toBe('A');
      expect(findTitleLink().attributes('href')).toBe('/-/repository');
      expect(findTitleLink().classes()).toEqual(
        expect.arrayContaining(['!gl-text-strong', '!gl-no-underline']),
      );
    });

    describe('when the title link is clicked', () => {
      beforeEach(async () => {
        createWrapper();
        const link = findTitleLink();
        link.element.addEventListener('click', (e) => e.preventDefault());
        await link.trigger('click');
      });

      it('emits navigate with the item id', () => {
        expect(wrapper.emitted('navigate')).toEqual([['repository']]);
      });
    });

    it('stretches the title link over the whole tile', () => {
      createWrapper();
      expect(wrapper.classes()).toContain('gl-relative');
      expect(findContent().classes()).not.toContain('gl-relative');
      expect(findTitleLink().classes()).toContain('gl-stretched-link');
    });

    it('raises the pin action above the stretched link click target', () => {
      createWrapper();
      expect(findPinButton().classes()).toEqual(expect.arrayContaining(['gl-relative', 'gl-z-1']));
    });
  });

  describe('focus()', () => {
    describe('when the item has a link', () => {
      beforeEach(() => {
        createWrapper();
        wrapper.vm.focus();
      });

      it('moves keyboard focus to the title link', () => {
        expect(document.activeElement).toBe(findTitleLink().element);
      });
    });
  });

  describe('pinned state', () => {
    const findIconTile = () => wrapper.findByTestId('feature-library-item-icon');

    describe.each`
      pinned   | isPinnedTile | iconVariant  | borderClass
      ${false} | ${false}     | ${'subtle'}  | ${'gl-border-transparent'}
      ${true}  | ${true}      | ${'current'} | ${'gl-border-subtle'}
    `('when pinned is $pinned', ({ pinned, isPinnedTile, iconVariant, borderClass }) => {
      beforeEach(() => {
        createWrapper({ pinned });
      });

      it('uses the matching icon tile, icon variant and border class', () => {
        expect(findIconTile().classes('feature-library-pinned-icon')).toBe(isPinnedTile);
        expect(findIconTile().classes('gl-bg-subtle')).toBe(!isPinnedTile);
        expect(findIconTile().classes('group-hover:gl-bg-strong')).toBe(!isPinnedTile);
        expect(findIconTile().classes('gl-border-transparent')).toBe(isPinnedTile);
        expect(findIcon().props('variant')).toBe(iconVariant);
        expect(wrapper.classes()).toContain(borderClass);
      });
    });
  });

  describe('pinned state without pin support', () => {
    it('shows a pinned item like an unpinned one', () => {
      createWrapper({ pinned: true, supportsPins: false });

      expect(wrapper.findByTestId('feature-library-item-icon').classes()).toContain('gl-bg-subtle');
      expect(findIcon().props('variant')).toBe('subtle');
      expect(wrapper.classes()).toContain('gl-border-transparent');
    });
  });

  describe('pin button', () => {
    describe('when pins are not supported', () => {
      beforeEach(() => {
        createWrapper({ supportsPins: false });
      });

      it('is not rendered', () => {
        expect(findPinButton().exists()).toBe(false);
      });
    });

    describe('when pins are supported', () => {
      beforeEach(() => {
        createWrapper({ supportsPins: true });
      });

      it('is rendered', () => {
        expect(findPinButton().exists()).toBe(true);
      });
    });

    describe('when the item is not pinned', () => {
      beforeEach(() => {
        createWrapper({ pinned: false });
      });

      it('stays visible in a subtle tone', () => {
        expect(findPinButton().classes()).not.toContain('show-on-focus-or-hover--target');
        expect(findPinButton().classes()).toContain('!gl-text-subtle');
      });

      it('emits pin-toggle with nextState=true and the title', async () => {
        await findPinButton().trigger('click');
        expect(wrapper.emitted('pin-toggle')).toEqual([['repository', true, 'Repository']]);
      });

      it('shows "Pin to navigation" tooltip', () => {
        expect(getBinding(findPinButton().element, 'gl-tooltip').value).toBe('Pin to navigation');
      });
    });

    describe('when the item is pinned', () => {
      beforeEach(() => {
        createWrapper({ pinned: true });
      });

      it('uses the default tone', () => {
        expect(findPinButton().classes()).not.toContain('!gl-text-subtle');
      });

      it('emits pin-toggle with nextState=false and the title', async () => {
        await findPinButton().trigger('click');
        expect(wrapper.emitted('pin-toggle')).toEqual([['repository', false, 'Repository']]);
      });

      it('shows "Unpin from navigation" tooltip', () => {
        expect(getBinding(findPinButton().element, 'gl-tooltip').value).toBe(
          'Unpin from navigation',
        );
      });
    });

    describe.each`
      pinned   | icon
      ${false} | ${'thumbtack'}
      ${true}  | ${'thumbtack-solid'}
    `('when pinned is $pinned', ({ pinned, icon }) => {
      beforeEach(() => {
        createWrapper({ pinned });
      });

      it('shows the matching icon without the selected state', () => {
        expect(findPinButton().props('icon')).toBe(icon);
        expect(findPinButton().props('selected')).toBe(false);
      });

      it('keeps the "Pin" aria-label', () => {
        expect(findPinButton().attributes('aria-label')).toBe('Pin Repository');
      });

      it('sets aria-pressed to match pinned', () => {
        expect(findPinButton().attributes('aria-pressed')).toBe(String(pinned));
      });
    });
  });
});
