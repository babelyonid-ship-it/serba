import { GlCollapsibleListbox } from '@gitlab/ui';
import MockAdapter from 'axios-mock-adapter';
import { HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import NewEnvironmentsDropdown from '~/feature_flags/components/new_environments_dropdown.vue';
import axios from '~/lib/utils/axios_utils';

const TEST_HOST = '/test';
const TEST_SEARCH = 'production';

describe('New Environments Dropdown', () => {
  let wrapper;
  let axiosMock;

  const createWrapper = (axiosResult = [], props = {}) => {
    axiosMock = new MockAdapter(axios);
    axiosMock.onGet(TEST_HOST).reply(HTTP_STATUS_OK, axiosResult);

    wrapper = shallowMountExtended(NewEnvironmentsDropdown, {
      propsData: props,
      provide: { environmentsEndpoint: TEST_HOST },
      stubs: {
        GlCollapsibleListbox,
      },
    });
  };

  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findCreateEnvironmentButton = () => wrapper.findComponentByTestId('add-environment-button');

  afterEach(() => {
    axiosMock.restore();
  });

  describe('before results', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('shows a loading icon', () => {
      expect(findListbox().props('searching')).toBe(true);
    });

    it('does not show any dropdown items', () => {
      expect(findListbox().props('items')).toEqual([]);
    });
  });

  describe('with empty results', () => {
    beforeEach(async () => {
      createWrapper();
      findListbox().vm.$emit('search', TEST_SEARCH);
      await axios.waitForAll();
    });

    it('displays a Create item label', () => {
      expect(findCreateEnvironmentButton().text()).toBe(`Create ${TEST_SEARCH}`);
    });

    describe('when the Create item is clicked', () => {
      beforeEach(() => {
        findCreateEnvironmentButton().vm.$emit('click');
      });

      it('emits a new scope', () => {
        expect(wrapper.emitted('add')).toEqual([[TEST_SEARCH]]);
      });
    });
  });

  describe('with results', () => {
    beforeEach(async () => {
      createWrapper(['prod', 'production']);
      findListbox().vm.$emit('search', TEST_SEARCH);
      await axios.waitForAll();
    });

    it('populates results properly', () => {
      expect(findListbox().props().items).toHaveLength(2);
    });

    it('emits an add on selection', () => {
      findListbox().vm.$emit('select', ['prod']);
      expect(wrapper.emitted('add')).toEqual([['prod']]);
    });

    it('does not display a message about no results', () => {
      expect(wrapper.findComponent({ ref: 'noResults' }).exists()).toBe(false);
    });

    it('does not display a footer with the create button', () => {
      expect(findCreateEnvironmentButton().exists()).toBe(false);
    });
  });

  describe('with excluded environments', () => {
    beforeEach(async () => {
      createWrapper(['prod', 'production'], { excludedEnvironments: ['prod'] });
      findListbox().vm.$emit('search', TEST_SEARCH);
      await axios.waitForAll();
    });

    it('does not show excluded environments in the dropdown items', () => {
      expect(findListbox().props('items')).toEqual([{ text: 'production', value: 'production' }]);
    });

    it('shows an excluded environment again after it is removed from the exclusions', async () => {
      await wrapper.setProps({ excludedEnvironments: [] });

      expect(findListbox().props('items')).toHaveLength(2);
    });

    describe('when all results are excluded', () => {
      beforeEach(async () => {
        await wrapper.setProps({ excludedEnvironments: ['prod', 'production'] });
      });

      it('does not display the create button', () => {
        expect(findCreateEnvironmentButton().exists()).toBe(false);
      });
    });
  });
});
