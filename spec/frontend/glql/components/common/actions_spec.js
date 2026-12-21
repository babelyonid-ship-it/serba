import { nextTick } from 'vue';
import { GlDisclosureDropdown } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import GlqlActions from '~/glql/components/common/actions.vue';

describe('GlqlActions', () => {
  let wrapper;

  const findDropdown = () => wrapper.findComponent(GlDisclosureDropdown);

  const createComponent = (props = {}) => {
    wrapper = mountExtended(GlqlActions, {
      propsData: {
        ...props,
      },
    });
  };

  beforeEach(() => {
    createComponent();
  });

  it('renders the dropdown component', () => {
    expect(findDropdown().exists()).toBe(true);
  });

  it('sets correct text for dropdown', () => {
    expect(findDropdown().props('toggleText')).toBe('Embedded view options');
  });

  describe.each`
    actionsCount | availableActions                                             | showCopyContents
    ${'three'}   | ${['View source', 'Copy source', 'Reload']}                  | ${false}
    ${'four'}    | ${['View source', 'Copy source', 'Copy contents', 'Reload']} | ${true}
  `(
    'when showCopyContents is $showCopyContents',
    ({ actionsCount, availableActions, showCopyContents }) => {
      beforeEach(() => {
        createComponent({ showCopyContents });
      });

      it(`passes ${actionsCount} items to dropdown`, () => {
        const items = findDropdown().props('items');
        expect(items).toHaveLength(availableActions.length);
        items.forEach((item, index) => {
          expect(item.text).toBe(availableActions[index]);
        });
      });
    },
  );

  describe('dropdown actions', () => {
    describe.each`
      index | event
      ${0}  | ${'view-source'}
      ${1}  | ${'copy-source'}
      ${2}  | ${'reload'}
    `('when the $event item is clicked', ({ index, event }) => {
      beforeEach(async () => {
        findDropdown().props('items')[index].action();
        await nextTick();
      });

      it(`emits ${event} event`, () => {
        expect(wrapper.emitted(event).at(0)).toEqual([]);
      });
    });

    describe('when copy contents is clicked', () => {
      beforeEach(async () => {
        createComponent({ showCopyContents: true });
        findDropdown().props('items')[2].action();
        await nextTick();
      });

      it('emits copy-as-gfm event', () => {
        expect(wrapper.emitted('copy-as-gfm').at(0)).toEqual([]);
      });
    });
  });

  describe('dropdown visibility handling', () => {
    describe('when dropdown is shown', () => {
      beforeEach(async () => {
        createComponent({ showCopyContents: true });
        findDropdown().vm.$emit('shown');
        await nextTick();
      });

      it('updates cachedShowCopy and sets isDropdownVisible', async () => {
        expect(wrapper.vm.cachedShowCopy).toBe(true);
        expect(wrapper.vm.isDropdownVisible).toBe(true);

        await wrapper.setProps({ showCopyContents: false });

        expect(wrapper.vm.cachedShowCopy).toBe(true);
      });
    });
  });
});
