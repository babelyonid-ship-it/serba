import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import PanelGroupBy from 'ee/security_dashboard/components/panels/panel_group_by.vue';

describe('PanelGroupBy', () => {
  let wrapper;

  const createComponent = (props = { value: 'severity' }) => {
    wrapper = shallowMountExtended(PanelGroupBy, {
      propsData: {
        ...props,
      },
    });
  };

  const findSeverityButton = () => wrapper.findComponentByTestId('severity-button');
  const findReportTypeButton = () => wrapper.findComponentByTestId('reportType-button');
  const findAllButton = () => wrapper.findComponentByTestId('all-button');

  it('renders severity group by button', () => {
    createComponent();
    expect(findSeverityButton().text()).toBe('Severity');
  });

  it('renders reportType group by button', () => {
    createComponent();
    expect(findReportTypeButton().text()).toBe('Report Type');
  });

  it('does not render the "All" group by button by default', () => {
    createComponent();
    expect(findAllButton().exists()).toBe(false);
  });

  describe('when showAll is true', () => {
    it('renders the "All" group by button', () => {
      createComponent({ value: 'all', showAll: true });
      expect(findAllButton().text()).toBe('All');
    });

    describe('when the value is "all"', () => {
      beforeEach(() => {
        createComponent({ value: 'all', showAll: true });
      });

      it('marks the "All" button as selected', () => {
        expect(findAllButton().props('selected')).toBe(true);
        expect(findSeverityButton().props('selected')).toBe(false);
      });
    });

    describe('when the "All" button is clicked', () => {
      beforeEach(() => {
        createComponent({ value: 'severity', showAll: true });
        findAllButton().vm.$emit('click');
      });

      it('emits input event with "all"', () => {
        expect(wrapper.emitted('input')).toMatchObject([['all']]);
      });
    });
  });

  describe.each([
    ['severity', findSeverityButton, findReportTypeButton],
    ['reportType', findReportTypeButton, findSeverityButton],
  ])('when %p value is passed', (value, selectedFn, unselectedFn) => {
    beforeEach(() => {
      createComponent({ value });
    });

    it('sets the correct button as selected', () => {
      expect(selectedFn().props('selected')).toBe(true);
      expect(unselectedFn().props('selected')).toBe(false);
    });
  });

  describe.each([
    ['severity', findSeverityButton],
    ['reportType', findReportTypeButton],
  ])('when %p button is clicked', (value, findFn) => {
    beforeEach(() => {
      createComponent({ value });
      findFn().vm.$emit('click');
    });

    it('emits the correct event', () => {
      expect(wrapper.emitted('input')).toMatchObject([[value]]);
    });
  });
});
