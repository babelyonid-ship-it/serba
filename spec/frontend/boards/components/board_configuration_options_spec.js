import { shallowMount } from '@vue/test-utils';
import BoardConfigurationOptions from '~/boards/components/board_configuration_options.vue';

describe('BoardConfigurationOptions', () => {
  let wrapper;

  const defaultProps = {
    hideBacklogList: false,
    hideClosedList: false,
    readonly: false,
  };

  const createComponent = (props = {}) => {
    wrapper = shallowMount(BoardConfigurationOptions, {
      propsData: { ...defaultProps, ...props },
    });
  };

  const backlogListCheckbox = () => wrapper.findComponent('[data-testid="backlog-list-checkbox"]');
  const closedListCheckbox = () => wrapper.findComponent('[data-testid="closed-list-checkbox"]');

  const checkboxAssert = (backlogCheckbox, closedCheckbox) => {
    expect(backlogListCheckbox().attributes('checked')).toEqual(
      backlogCheckbox ? undefined : 'true',
    );
    expect(closedListCheckbox().attributes('checked')).toEqual(closedCheckbox ? undefined : 'true');
  };

  describe.each`
    backlogCheckboxValue | closedCheckboxValue
    ${true}              | ${true}
    ${true}              | ${false}
    ${false}             | ${true}
    ${false}             | ${false}
  `(
    'when one is $backlogCheckboxValue and other is $closedCheckboxValue',
    ({ backlogCheckboxValue, closedCheckboxValue }) => {
      beforeEach(() => {
        createComponent({
          hideBacklogList: backlogCheckboxValue,
          hideClosedList: closedCheckboxValue,
        });
      });

      it('renders two checkbox', () => {
        checkboxAssert(backlogCheckboxValue, closedCheckboxValue);
      });
    },
  );

  it('emits a correct value on backlog checkbox change', () => {
    createComponent();

    backlogListCheckbox().vm.$emit('change');

    expect(wrapper.emitted('update:hide-backlog-list')).toEqual([[true]]);
  });

  it('emits a correct value on closed checkbox change', () => {
    createComponent();

    closedListCheckbox().vm.$emit('change');

    expect(wrapper.emitted('update:hide-closed-list')).toEqual([[true]]);
  });

  describe('when user does not have edit rights', () => {
    beforeEach(() => {
      createComponent({ readonly: true });
    });

    it('renders checkboxes disabled', () => {
      expect(closedListCheckbox().attributes('disabled')).toBeDefined();
      expect(backlogListCheckbox().attributes('disabled')).toBeDefined();
    });
  });

  describe('when user has edit rights', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders checkboxes enabled', () => {
      expect(closedListCheckbox().attributes('disabled')).toBeUndefined();
      expect(backlogListCheckbox().attributes('disabled')).toBeUndefined();
    });
  });
});
