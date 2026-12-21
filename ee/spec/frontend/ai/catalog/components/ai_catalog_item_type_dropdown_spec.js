import { GlCollapsibleListbox } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import AiCatalogItemTypeDropdown from 'ee/ai/catalog/components/ai_catalog_item_type_dropdown.vue';
import {
  AI_CATALOG_ITEM_TYPE_FILTER_ALL,
  AI_CATALOG_ITEM_TYPE_FILTER_AGENTS,
  AI_CATALOG_ITEM_TYPE_FILTER_FLOWS,
  AI_CATALOG_ITEM_TYPE_FILTER_SKILLS,
} from 'ee/ai/catalog/constants';

describe('AiCatalogItemTypeDropdown', () => {
  let wrapper;

  const createComponent = ({ props = {}, glFeatures = { aiCatalogSkills: true } } = {}) => {
    wrapper = mountExtended(AiCatalogItemTypeDropdown, {
      propsData: props,
      provide: { glFeatures },
    });
  };

  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findItemValues = () =>
    findListbox()
      .props('items')
      .map(({ value }) => value);

  it('renders the listbox with a Type header', () => {
    createComponent();

    expect(findListbox().props('headerText')).toBe('Type');
  });

  it('renders an option for each item type, keyed by its URL value', () => {
    createComponent();

    expect(findListbox().props('items')).toEqual([
      { value: AI_CATALOG_ITEM_TYPE_FILTER_ALL, text: 'All items' },
      { value: AI_CATALOG_ITEM_TYPE_FILTER_AGENTS, text: 'Agents', icon: 'agent-ai' },
      { value: AI_CATALOG_ITEM_TYPE_FILTER_FLOWS, text: 'Flows', icon: 'flow-ai' },
      { value: AI_CATALOG_ITEM_TYPE_FILTER_SKILLS, text: 'Skills', icon: 'document' },
    ]);
  });

  it('renders an icon for each item type except All items', () => {
    createComponent();

    expect(wrapper.findAllByTestId('item-type-icon')).toHaveLength(3);
  });

  describe('with aiCatalogSkills disabled', () => {
    beforeEach(() => {
      createComponent({ glFeatures: {} });
    });

    it('hides the Skills option', () => {
      expect(findItemValues()).toEqual([
        AI_CATALOG_ITEM_TYPE_FILTER_ALL,
        AI_CATALOG_ITEM_TYPE_FILTER_AGENTS,
        AI_CATALOG_ITEM_TYPE_FILTER_FLOWS,
      ]);
    });
  });

  it.each`
    value                                 | glFeatures                    | expected
    ${undefined}                          | ${{ aiCatalogSkills: true }}  | ${AI_CATALOG_ITEM_TYPE_FILTER_ALL}
    ${AI_CATALOG_ITEM_TYPE_FILTER_AGENTS} | ${{ aiCatalogSkills: true }}  | ${AI_CATALOG_ITEM_TYPE_FILTER_AGENTS}
    ${AI_CATALOG_ITEM_TYPE_FILTER_SKILLS} | ${{ aiCatalogSkills: true }}  | ${AI_CATALOG_ITEM_TYPE_FILTER_SKILLS}
    ${AI_CATALOG_ITEM_TYPE_FILTER_SKILLS} | ${{ aiCatalogSkills: false }} | ${AI_CATALOG_ITEM_TYPE_FILTER_ALL}
    ${'unknown'}                          | ${{ aiCatalogSkills: true }}  | ${AI_CATALOG_ITEM_TYPE_FILTER_ALL}
  `('selects $expected for value $value', ({ value, glFeatures, expected }) => {
    createComponent({ props: { value }, glFeatures });

    expect(findListbox().props('selected')).toBe(expected);
  });

  describe('selecting a type', () => {
    beforeEach(() => {
      createComponent({ props: { value: AI_CATALOG_ITEM_TYPE_FILTER_FLOWS } });
    });

    it('emits select with the selected type', () => {
      findListbox().vm.$emit('select', AI_CATALOG_ITEM_TYPE_FILTER_AGENTS);

      expect(wrapper.emitted('select')).toEqual([[AI_CATALOG_ITEM_TYPE_FILTER_AGENTS]]);
    });

    it('does not emit select for the current type', () => {
      findListbox().vm.$emit('select', AI_CATALOG_ITEM_TYPE_FILTER_FLOWS);

      expect(wrapper.emitted('select')).toBeUndefined();
    });
  });
});
