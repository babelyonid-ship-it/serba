import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import RunnerDetail from '~/ci/runner/components/runner_detail.vue';

describe('RunnerDetail', () => {
  let wrapper;
  const createWrapper = ({ props, slots }) => {
    wrapper = shallowMountExtended(RunnerDetail, {
      propsData: props,
      slots,
    });
  };
  const findLabelText = () => wrapper.findByTestId('label-slot').text();
  const findValueText = () => wrapper.findByTestId('value-slot').text();

  describe('when a label prop is provided', () => {
    beforeEach(() => {
      createWrapper({ props: { label: 'Field Name' } });
    });

    it('renders the label slot', () => {
      expect(findLabelText()).toBe('Field Name');
    });
  });

  describe('when no label prop is provided', () => {
    beforeEach(() => {
      createWrapper({ props: {} });
    });

    it('does not render the label slot', () => {
      expect(findLabelText()).toBe('');
    });
  });

  describe('when a value prop is provided', () => {
    beforeEach(() => {
      createWrapper({ props: { value: 'testValue' } });
    });

    it('renders the value slot', () => {
      expect(findValueText()).toBe('testValue');
    });
  });

  describe('when no value prop is provided', () => {
    beforeEach(() => {
      createWrapper({ props: {} });
    });

    it('renders the emptyValue', () => {
      expect(findValueText()).toBe('None');
    });
  });

  describe('when both label and value props are provided', () => {
    beforeEach(() => {
      createWrapper({ props: { label: 'Field Name', value: 'testValue' } });
    });

    it('renders both the label and value slots', () => {
      expect(findLabelText()).toBe('Field Name');
      expect(findValueText()).toBe('testValue');
    });
  });

  describe('when a label slot is provided', () => {
    beforeEach(() => {
      createWrapper({
        slots: {
          label: 'Label Slot Test',
        },
      });
    });

    it('renders the label slot', () => {
      expect(findLabelText()).toBe('Label Slot Test');
    });
  });

  describe('when no label slot is provided', () => {
    beforeEach(() => {
      createWrapper({
        slots: {},
      });
    });

    it('does not render the label slot', () => {
      expect(findLabelText()).toBe('');
    });
  });

  describe('when a value slot is provided', () => {
    beforeEach(() => {
      createWrapper({
        slots: {
          value: 'Value Slot Test',
        },
      });
    });

    it('renders the value slot', () => {
      expect(findValueText()).toBe('Value Slot Test');
    });
  });

  describe('when no value slot is provided', () => {
    beforeEach(() => {
      createWrapper({
        slots: {},
      });
    });

    it('renders the emptyValue', () => {
      expect(findValueText()).toBe('None');
    });
  });

  describe('when both label and value slots are provided', () => {
    beforeEach(() => {
      createWrapper({ slots: { label: 'Label Slot Test', value: 'Value Slot Test' } });
    });

    it('renders both the label and value slots', () => {
      expect(findLabelText()).toBe('Label Slot Test');
      expect(findValueText()).toBe('Value Slot Test');
    });
  });
});
