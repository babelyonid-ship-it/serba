import { GlButton } from '@gitlab/ui';
import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import ListItem from '~/vue_shared/components/registry/list_item.vue';

describe('list item', () => {
  let wrapper;

  const findLeftActionSlot = () => wrapper.findByTestId('left-action');
  const findLeftPrimarySlot = () => wrapper.findByTestId('left-primary');
  const findLeftSecondarySlot = () => wrapper.findByTestId('left-secondary');
  const findRightPrimarySlot = () => wrapper.findByTestId('right-primary');
  const findRightSecondarySlot = () => wrapper.findByTestId('right-secondary');
  const findRightActionSlot = () => wrapper.findByTestId('right-action');
  const findDetailsSlot = (name) => wrapper.findByTestId(name);
  const findToggleDetailsButton = () => wrapper.findComponent(GlButton);

  const mountComponent = (propsData, slots) => {
    wrapper = shallowMountExtended(ListItem, {
      propsData,
      slots: {
        'left-action': '<div data-testid="left-action" />',
        'left-primary': '<div data-testid="left-primary" />',
        'left-secondary': '<div data-testid="left-secondary" />',
        'right-primary': '<div data-testid="right-primary" />',
        'right-secondary': '<div data-testid="right-secondary" />',
        'right-action': '<div data-testid="right-action" />',
        ...slots,
      },
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
    });
  };

  describe.each`
    slotName             | finderFunction
    ${'left-primary'}    | ${findLeftPrimarySlot}
    ${'left-secondary'}  | ${findLeftSecondarySlot}
    ${'right-primary'}   | ${findRightPrimarySlot}
    ${'right-secondary'} | ${findRightSecondarySlot}
    ${'left-action'}     | ${findLeftActionSlot}
    ${'right-action'}    | ${findRightActionSlot}
  `('$slotName slot', ({ finderFunction, slotName }) => {
    describe('when the slot is filled', () => {
      beforeEach(() => {
        mountComponent();
      });

      it('renders the slot', () => {
        expect(finderFunction().exists()).toBe(true);
      });
    });

    describe('when the slot is empty', () => {
      beforeEach(() => {
        mountComponent({}, { [slotName]: '' });
      });

      it('does not render the slot', () => {
        expect(finderFunction().exists()).toBe(false);
      });
    });
  });

  describe.each`
    slotNames
    ${['details-foo']}
    ${['details-foo', 'details-bar']}
    ${['details-foo', 'details-bar', 'details-baz']}
  `('$slotNames details slots', ({ slotNames }) => {
    const slotMocks = slotNames.reduce((acc, current) => {
      acc[current] = `<div data-testid="${current}" />`;
      return acc;
    }, {});

    describe('when details is shown', () => {
      beforeEach(async () => {
        mountComponent({}, slotMocks);

        await nextTick();
        findToggleDetailsButton().vm.$emit('click');

        await nextTick();
      });

      it('renders the details slots', () => {
        slotNames.forEach((name) => {
          expect(findDetailsSlot(name).exists()).toBe(true);
        });
      });
    });
    describe('when details are not shown', () => {
      beforeEach(() => {
        mountComponent({}, slotMocks);
      });

      it('does not render the details slots', () => {
        slotNames.forEach((name) => {
          expect(findDetailsSlot(name).exists()).toBe(false);
        });
      });
    });
  });

  describe('details toggle button', () => {
    it('is visible with at least one details slot', async () => {
      mountComponent({}, { 'details-foo': '<span></span>' });
      await nextTick();
      expect(findToggleDetailsButton().exists()).toBe(true);
    });

    describe('when visible', () => {
      beforeEach(async () => {
        mountComponent({}, { 'details-foo': '<span></span>' });
        await nextTick();
      });

      it('has tooltip', () => {
        const tooltip = getBinding(findToggleDetailsButton().element, 'gl-tooltip');

        expect(tooltip).toBeDefined();
        expect(findToggleDetailsButton().attributes('title')).toBe('Show details');
      });

      it('has correct attributes and props', () => {
        expect(findToggleDetailsButton().attributes()).toMatchObject({
          'aria-label': 'Show details',
          icon: 'chevron-down',
          title: 'Show details',
        });
      });

      describe('when clicked', () => {
        beforeEach(async () => {
          findToggleDetailsButton().vm.$emit('click');
          await nextTick();
        });

        it('has correct attributes and props', () => {
          expect(findToggleDetailsButton().attributes()).toMatchObject({
            'aria-expanded': 'true',
            'aria-label': 'Hide details',
            icon: 'chevron-up',
            title: 'Hide details',
          });
        });
      });
    });

    it('is hidden without details slot', () => {
      mountComponent();
      expect(findToggleDetailsButton().exists()).toBe(false);
    });
  });

  describe('borders and selection', () => {
    describe.each`
      first    | selected | shouldHave                                 | shouldNotHave
      ${true}  | ${true}  | ${['gl-bg-blue-50', 'gl-border-blue-200']} | ${['gl-border-t-transparent', 'gl-border-t-default']}
      ${false} | ${true}  | ${['gl-bg-blue-50', 'gl-border-blue-200']} | ${['gl-border-t-transparent', 'gl-border-t-default']}
      ${true}  | ${false} | ${['gl-border-b-default']}                 | ${['gl-bg-blue-50', 'gl-border-blue-200']}
      ${false} | ${false} | ${['gl-border-b-default']}                 | ${['gl-bg-blue-50', 'gl-border-blue-200']}
    `(
      'when first is $first and selected is $selected',
      ({ first, selected, shouldHave, shouldNotHave }) => {
        beforeEach(() => {
          mountComponent({ first, selected });
        });

        it('adds and omits the border and selection classes', () => {
          expect(wrapper.classes()).toEqual(expect.arrayContaining(shouldHave));

          expect(wrapper.classes()).toEqual(expect.not.arrayContaining(shouldNotHave));
        });
      },
    );
  });
});
