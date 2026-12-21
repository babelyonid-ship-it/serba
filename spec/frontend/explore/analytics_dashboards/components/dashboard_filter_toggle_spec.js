import { GlLoadingIcon } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import DashboardFilterToggle from '~/explore/analytics_dashboards/components/dashboard_filter_toggle.vue';

describe('DashboardFilterToggle', () => {
  let wrapper;

  const accessibilityAttributes = {
    id: 'toggle-id',
    role: 'combobox',
    'aria-controls': 'panel-id',
    'aria-expanded': 'false',
    'aria-haspopup': 'listbox',
    'aria-labelledby': 'toggle-id',
  };

  const createComponent = (props = {}) => {
    wrapper = mountExtended(DashboardFilterToggle, {
      propsData: {
        label: 'Period',
        value: 'Last 30 days',
        accessibilityAttributes,
        ...props,
      },
    });
  };

  const findButton = () => wrapper.find('button');
  const listenOnWrapper = () => {
    const onWrapperClick = jest.fn();
    wrapper.element.parentElement.addEventListener('click', onWrapperClick);
    return onWrapperClick;
  };

  describe('by default', () => {
    beforeEach(() => createComponent());

    it('shows the label before the value', () => {
      expect(wrapper.findByTestId('dashboard-filter-toggle-label').text()).toBe('Period');
      expect(wrapper.findByTestId('dashboard-filter-toggle-value').text()).toBe('Last 30 days');
    });

    it('names the button by its label and value', () => {
      expect(findButton().attributes('aria-label')).toBe('Period: Last 30 days');
    });

    // aria-labelledby outranks aria-label, so keeping it would hide the name above.
    it('wires the button to its panel without the listbox label reference', () => {
      expect(findButton().attributes()).toMatchObject({
        id: 'toggle-id',
        role: 'combobox',
        'aria-controls': 'panel-id',
        'aria-expanded': 'false',
        'aria-haspopup': 'listbox',
      });
      expect(findButton().attributes('aria-labelledby')).toBeUndefined();
    });

    it('is enabled', () => {
      expect(findButton().attributes('aria-disabled')).toBeUndefined();
      expect(wrapper.findComponent(GlLoadingIcon).exists()).toBe(false);
    });

    // The listbox listens for clicks on the toggle's wrapper.
    it('lets a click through to open the panel', () => {
      const onWrapperClick = listenOnWrapper();

      findButton().trigger('click');

      expect(onWrapperClick).toHaveBeenCalledTimes(1);
    });
  });

  it('follows a new value in its name', async () => {
    createComponent();

    await wrapper.setProps({ value: 'Last 7 days' });

    expect(findButton().attributes('aria-label')).toBe('Period: Last 7 days');
  });

  describe('while loading', () => {
    beforeEach(() => createComponent({ loading: true }));

    it('shows a spinner and is marked disabled', () => {
      expect(wrapper.findComponent(GlLoadingIcon).exists()).toBe(true);
      expect(findButton().attributes('aria-disabled')).toBe('true');
    });

    it('keeps a click from opening the panel', () => {
      const onWrapperClick = listenOnWrapper();

      findButton().trigger('click');

      expect(onWrapperClick).not.toHaveBeenCalled();
    });
  });
});
