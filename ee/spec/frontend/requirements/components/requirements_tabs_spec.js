import { GlTab, GlBadge, GlButton, GlTabs, GlDisclosureDropdown } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';

import { nextTick } from 'vue';
import { stubComponent } from 'helpers/stub_component';
import RequirementsTabs from 'ee/requirements/components/requirements_tabs.vue';
import { filterState } from 'ee/requirements/constants';

import { mockRequirementsCount } from '../mock_data';

const createComponent = ({
  filterBy = filterState.opened,
  requirementsCount = mockRequirementsCount,
  showCreateForm = false,
  canCreateRequirement = true,
} = {}) =>
  shallowMount(RequirementsTabs, {
    propsData: {
      filterBy,
      requirementsCount,
      showCreateForm,
      canCreateRequirement,
    },
    stubs: {
      GlTabs,
      GlTab: stubComponent(GlTab, { template: '<div><slot name="title" /><slot /></div>' }),
    },
  });

describe('RequirementsTabs', () => {
  let wrapper;

  const findGlButton = () => wrapper.findComponent(GlButton);
  const findGlDisclosureDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findAllGlTabs = () => wrapper.findAllComponents(GlTab);

  beforeEach(() => {
    wrapper = createComponent();
  });

  describe('template', () => {
    it('renders "Open" tab', () => {
      const tabEl = findAllGlTabs().at(0);

      expect(tabEl.text()).toContain('Open');
      expect(tabEl.findComponent(GlBadge).text()).toBe(`${mockRequirementsCount.OPENED}`);
    });

    it('renders "Archived" tab', () => {
      const tabEl = findAllGlTabs().at(1);

      expect(tabEl.text()).toContain('Archived');
      expect(tabEl.findComponent(GlBadge).text()).toBe(`${mockRequirementsCount.ARCHIVED}`);
    });

    it('renders "All" tab', () => {
      const tabEl = findAllGlTabs().at(2);

      expect(tabEl.text()).toContain('All');
      expect(tabEl.findComponent(GlBadge).text()).toBe(`${mockRequirementsCount.ALL}`);
    });

    it('renders class `active` on currently selected tab', () => {
      const tabEl = findAllGlTabs().at(0);

      expect(tabEl.props('active')).toBe(true);
    });

    describe('when current tab is "Open" tab', () => {
      it('renders "New requirement" button', async () => {
        wrapper.setProps({
          filterBy: filterState.opened,
        });

        await nextTick();

        expect(findGlButton().exists()).toBe(true);
        expect(findGlButton().text()).toBe('New requirement');
      });
    });

    describe('when current tab is not "Open" tab', () => {
      it('does not render "New requirement" button', async () => {
        wrapper.setProps({
          filterBy: filterState.archived,
        });

        await nextTick();

        expect(findGlButton().exists()).toBe(false);
      });
    });

    describe('when `canCreateRequirement` prop is false', () => {
      it('does not render "New requirement" button', async () => {
        wrapper.setProps({
          filterBy: filterState.opened,
          canCreateRequirement: false,
        });

        await nextTick();

        expect(findGlButton().exists()).toBe(false);
      });
    });

    describe('when `showCreateForm` is true', () => {
      it('disables "New requirement" button', async () => {
        wrapper.setProps({
          showCreateForm: true,
        });

        await nextTick();

        expect(findGlButton().props('disabled')).toBe(true);
        expect(findGlDisclosureDropdown().props('disabled')).toBe(true);
      });
    });
  });
});
