import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import NamespaceCatalogList from 'ee/ai/duo_agents_platform/components/catalog/namespace_catalog_list.vue';
import AiCatalogItemTypeDropdown from 'ee/ai/catalog/components/ai_catalog_item_type_dropdown.vue';
import {
  AI_CATALOG_ITEM_TYPE_FILTER_ALL,
  AI_CATALOG_ITEM_TYPE_FILTER_FLOWS,
  AI_CATALOG_ITEM_TYPE_FILTER_SKILLS,
} from 'ee/ai/catalog/constants';

describe('NamespaceCatalogList', () => {
  let wrapper;
  let mockRouter;

  const createComponent = ({ query = {}, glFeatures = { aiCatalogSkills: true } } = {}) => {
    mockRouter = { push: jest.fn() };
    wrapper = shallowMountExtended(NamespaceCatalogList, {
      mocks: { $route: { query }, $router: mockRouter },
      provide: { glFeatures },
    });
  };

  const findItemTypeDropdown = () => wrapper.findComponent(AiCatalogItemTypeDropdown);

  it.each`
    type                                  | glFeatures                    | expected
    ${undefined}                          | ${{ aiCatalogSkills: true }}  | ${AI_CATALOG_ITEM_TYPE_FILTER_ALL}
    ${'unknown'}                          | ${{ aiCatalogSkills: true }}  | ${AI_CATALOG_ITEM_TYPE_FILTER_ALL}
    ${AI_CATALOG_ITEM_TYPE_FILTER_FLOWS}  | ${{ aiCatalogSkills: true }}  | ${AI_CATALOG_ITEM_TYPE_FILTER_FLOWS}
    ${AI_CATALOG_ITEM_TYPE_FILTER_SKILLS} | ${{ aiCatalogSkills: true }}  | ${AI_CATALOG_ITEM_TYPE_FILTER_SKILLS}
    ${AI_CATALOG_ITEM_TYPE_FILTER_SKILLS} | ${{ aiCatalogSkills: false }} | ${AI_CATALOG_ITEM_TYPE_FILTER_ALL}
  `(
    'passes $expected to the dropdown for type query $type and features $glFeatures',
    ({ type, glFeatures, expected }) => {
      createComponent({ query: { type }, glFeatures });

      expect(findItemTypeDropdown().props('value')).toBe(expected);
    },
  );

  it('pushes the selected type to the route query, keeping existing params', () => {
    createComponent({ query: { view: 'discover' } });

    findItemTypeDropdown().vm.$emit('select', AI_CATALOG_ITEM_TYPE_FILTER_SKILLS);

    expect(mockRouter.push).toHaveBeenCalledWith({
      query: { view: 'discover', type: AI_CATALOG_ITEM_TYPE_FILTER_SKILLS },
    });
  });
});
