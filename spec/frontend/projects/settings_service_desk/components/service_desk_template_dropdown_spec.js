import { GlDropdown, GlDropdownSectionHeader, GlDropdownItem } from '@gitlab/ui';
import { mount } from '@vue/test-utils';
import { extendedWrapper } from 'helpers/vue_test_utils_helper';
import ServiceDeskTemplateDropdown from '~/projects/settings_service_desk/components/service_desk_setting.vue';
import { TEMPLATES } from './mock_data';

describe('ServiceDeskTemplateDropdown', () => {
  let wrapper;

  const findTemplateDropdown = () => wrapper.findComponent(GlDropdown);

  const createComponent = ({ props = {} } = {}) =>
    extendedWrapper(
      mount(ServiceDeskTemplateDropdown, {
        propsData: {
          isEnabled: true,
          isIssueTrackerEnabled: true,
          ...props,
        },
      }),
    );

  describe('templates dropdown', () => {
    it('renders a dropdown to choose a template', () => {
      wrapper = createComponent();

      expect(findTemplateDropdown().exists()).toBe(true);
    });

    it('renders a dropdown with a default value of "Choose a template"', () => {
      wrapper = createComponent();

      expect(findTemplateDropdown().props('text')).toEqual('Choose a template');
    });

    describe('when an initial template is selected', () => {
      beforeEach(() => {
        wrapper = createComponent({
          props: {
            initialSelectedTemplate: 'Bug',
            initialSelectedTemplateProjectId: 1,
            templates: TEMPLATES,
          },
        });
      });

      it('renders the selected template name as the dropdown text', () => {
        expect(findTemplateDropdown().props('text')).toEqual('Bug');
      });
    });

    describe('when the project has templates', () => {
      beforeEach(() => {
        wrapper = createComponent({
          props: { templates: TEMPLATES },
        });
      });

      it('renders a dropdown with header items', () => {
        const headerItems = wrapper.findAllComponents(GlDropdownSectionHeader);

        expect(headerItems).toHaveLength(1);
        expect(headerItems.at(0).text()).toBe(TEMPLATES[0]);
      });

      it('renders a dropdown with options', () => {
        const expectedTemplates = TEMPLATES[1];

        const items = wrapper.findAllComponents(GlDropdownItem);
        const dropdownList = expectedTemplates.map((_, index) => items.at(index).text());

        expect(items).toHaveLength(expectedTemplates.length);
        expect(dropdownList.includes('Bug')).toEqual(true);
        expect(dropdownList.includes('Documentation')).toEqual(true);
        expect(dropdownList.includes('Security release')).toEqual(true);
      });
    });
  });
});
