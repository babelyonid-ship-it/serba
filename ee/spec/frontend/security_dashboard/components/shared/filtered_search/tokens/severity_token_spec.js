import { GlFilteredSearchToken } from '@gitlab/ui';
import { nextTick } from 'vue';
import SearchSuggestion from 'ee/security_dashboard/components/shared/filtered_search/components/search_suggestion.vue';
import SeverityToken from 'ee/security_dashboard/components/shared/filtered_search/tokens/severity_token.vue';
import { OPERATORS_IS } from '~/vue_shared/components/filtered_search_bar/constants';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';

describe('Severity Token component', () => {
  let wrapper;

  const mockConfig = {
    multiSelect: true,
    unique: true,
    operators: OPERATORS_IS,
  };

  const createWrapper = ({
    value = {},
    active = false,
    stubs,
    mountFn = shallowMountExtended,
  } = {}) => {
    wrapper = mountFn(SeverityToken, {
      propsData: {
        config: mockConfig,
        value,
        active,
      },
      provide: {
        portalName: 'fake target',
        alignSuggestions: jest.fn(),
        termsAsTokens: () => false,
      },

      stubs: {
        SearchSuggestion,
        ...stubs,
      },
    });
  };

  const findFilteredSearchToken = () => wrapper.findComponent(GlFilteredSearchToken);
  const isOptionChecked = (v) =>
    wrapper.findComponentByTestId(`suggestion-${v}`).props('selected') === true;

  const clickDropdownItem = async (...ids) => {
    await Promise.all(
      ids.map((id) => {
        findFilteredSearchToken().vm.$emit('select', id);
        return nextTick();
      }),
    );

    findFilteredSearchToken().vm.$emit('complete');
    await nextTick();
  };

  const allOptionsExcept = (value) => {
    const exempt = Array.isArray(value) ? value : [value];

    return SeverityToken.items.map((i) => i.value).filter((i) => !exempt.includes(i));
  };

  describe('default view', () => {
    beforeEach(() => {
      createWrapper({ value: { data: ['ALL'] } });
    });

    it('shows the label', () => {
      expect(findFilteredSearchToken().props('value')).toEqual({ data: ['ALL'] });
      expect(wrapper.findByTestId('severity-token-placeholder').text()).toBe('All severities');
    });

    it('shows the dropdown with correct options', () => {
      const findDropdownOptions = () =>
        wrapper.findAllComponents(SearchSuggestion).wrappers.map((c) => c.text());

      expect(findDropdownOptions()).toEqual([
        'All severities',
        'Critical',
        'High',
        'Medium',
        'Low',
        'Info',
        'Unknown',
      ]);
    });
  });

  describe('item selection', () => {
    beforeEach(async () => {
      createWrapper({});
      await clickDropdownItem('ALL');
    });

    describe('when clicked on', () => {
      beforeEach(async () => {
        await clickDropdownItem('CRITICAL', 'HIGH');
      });

      it('toggles the item selection', async () => {
        expect(isOptionChecked('ALL')).toBe(false);
        expect(isOptionChecked('CRITICAL')).toBe(true);
        expect(isOptionChecked('HIGH')).toBe(true);

        // Select All items
        await clickDropdownItem('ALL');

        allOptionsExcept('ALL').forEach((value) => {
          expect(isOptionChecked(value)).toBe(false);
        });

        // Select low
        await clickDropdownItem('LOW');

        expect(isOptionChecked('LOW')).toBe(true);
        allOptionsExcept('LOW').forEach((value) => {
          expect(isOptionChecked(value)).toBe(false);
        });

        // Unselecting low should select all items once again
        await clickDropdownItem('LOW');

        expect(isOptionChecked('ALL')).toBe(true);
        allOptionsExcept('ALL').forEach((value) => {
          expect(isOptionChecked(value)).toBe(false);
        });
      });
    });
  });

  describe('toggle text', () => {
    const findSlotView = () => wrapper.findAllByTestId('filtered-search-token-segment').at(2);

    beforeEach(async () => {
      createWrapper({ value: {}, mountFn: mountExtended });

      // Let's set initial state as ALL. It's easier to manipulate because
      // selecting a new value should unselect this value automatically and
      // we can start from an empty state.
      await clickDropdownItem('ALL');
    });

    describe('when "All severities" option is selected', () => {
      beforeEach(async () => {
        await clickDropdownItem('ALL');
      });

      it('shows "All severities"', () => {
        expect(findSlotView().text()).toBe('All severities');
      });
    });

    describe('when critical and high severities are selected', () => {
      beforeEach(async () => {
        await clickDropdownItem('CRITICAL', 'HIGH');
      });

      it('shows "Critical, High"', () => {
        expect(findSlotView().text()).toBe('Critical, High');
      });
    });

    describe('when more than 2 options are selected', () => {
      beforeEach(async () => {
        await clickDropdownItem('CRITICAL', 'HIGH', 'LOW');
      });

      it('shows "Critical, High +1 more"', () => {
        expect(findSlotView().text()).toBe('Critical, High +1 more');
      });
    });

    describe('when only low severity is selected', () => {
      beforeEach(async () => {
        await clickDropdownItem('LOW');
      });

      it('shows "Low"', () => {
        expect(findSlotView().text()).toBe('Low');
      });
    });
  });
});
