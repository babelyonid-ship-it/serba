import { GlFilteredSearchSuggestion, GlTruncate, GlIcon } from '@gitlab/ui';
import SearchSuggestion from 'ee/security_dashboard/components/shared/filtered_search/components/search_suggestion.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';

describe('Search Suggestion', () => {
  let wrapper;

  const defaultProps = {
    text: 'My text',
    value: 'my_value',
    selected: false,
  };

  const createWrapper = (props = {}) => {
    wrapper = shallowMountExtended(SearchSuggestion, {
      propsData: {
        ...defaultProps,
        ...props,
      },
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
    });
  };

  const findGlSearchSuggestion = () => wrapper.findComponent(GlFilteredSearchSuggestion);

  describe.each`
    selected
    ${true}
    ${false}
  `('when selected is $selected', ({ selected }) => {
    beforeEach(() => {
      createWrapper({ selected });
    });

    it('renders search suggestions as expected', () => {
      const { text, value } = defaultProps;
      expect(wrapper.findByText(text).exists()).toBe(true);
      expect(findGlSearchSuggestion().props('value')).toBe(value);
      expect(wrapper.findComponent(GlIcon).classes('gl-invisible')).toBe(!selected);
    });
  });

  describe('when `truncate` property is true', () => {
    beforeEach(() => {
      createWrapper({ truncate: true });
    });

    it('renders the truncate component as the property dictates', () => {
      expect(wrapper.findComponent(GlTruncate).exists()).toBe(true);
    });

    it('passes the text to the truncate component', () => {
      const { text } = defaultProps;
      expect(wrapper.findComponent(GlTruncate).props('text')).toBe(text);
    });
  });

  describe('when `truncate` property is false', () => {
    beforeEach(() => {
      createWrapper({ truncate: false });
    });

    it('renders the truncate component as the property dictates', () => {
      expect(wrapper.findComponent(GlTruncate).exists()).toBe(false);
    });
  });

  describe('tooltip', () => {
    const findTooltipIcon = () => wrapper.findByTestId('tooltip-icon');

    describe('when tooltipText is provided', () => {
      let tooltipText;
      let tooltip;

      beforeEach(() => {
        tooltipText = 'Help text';
        createWrapper({ tooltipText });
        tooltip = getBinding(findTooltipIcon().element, 'gl-tooltip');
      });

      it('shows tooltip icon', () => {
        expect(tooltip).toBeDefined();
        expect(findTooltipIcon().attributes('title')).toBe(tooltipText);
      });
    });

    describe('when tooltipText is empty', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('hides tooltip icon', () => {
        expect(findTooltipIcon().exists()).toBe(false);
      });
    });
  });
});
