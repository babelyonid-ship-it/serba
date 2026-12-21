import { shallowMount } from '@vue/test-utils';
import { GlFormGroup } from '@gitlab/ui';
import GroupsSelector from 'ee/security_orchestration/components/policy_editor/scan_result/advanced_settings/policy_exceptions/groups_selector.vue';
import ScopedGroupsDropdown from 'ee/security_orchestration/components/shared/scoped_groups_dropdown.vue';

describe('GroupsSelector', () => {
  let wrapper;

  const defaultProvide = {
    assignedPolicyProject: {
      fullPath: 'test-group/test-project',
    },
  };

  const createWrapper = ({ props = {}, provide = defaultProvide } = {}) => {
    wrapper = shallowMount(GroupsSelector, {
      propsData: props,
      provide,
    });
  };

  const findFormGroup = () => wrapper.findComponent(GlFormGroup);
  const findScopedGroupsDropdown = () => wrapper.findComponent(ScopedGroupsDropdown);

  describe('component structure', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('renders the wrapper div with correct classes', () => {
      expect(wrapper.classes()).toEqual(['gl-w-full', 'gl-px-3', 'gl-py-4']);
    });

    it('renders GlFormGroup with correct attributes', () => {
      const formGroup = findFormGroup();
      expect(formGroup.exists()).toBe(true);
      expect(formGroup.attributes('id')).toBe('groups-list');
      expect(formGroup.props('labelFor')).toBe('groups-list');
      expect(formGroup.classes()).toContain('gl-w-full');
    });

    it('renders ScopedGroupsDropdown with correct attributes', () => {
      const dropdown = findScopedGroupsDropdown();

      expect(dropdown.exists()).toBe(true);
      expect(dropdown.props('includeDescendants')).toBe(true);
    });
  });

  describe('ScopedGroupsDropdown props', () => {
    describe('when assignedPolicyProject exists', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('passes correct fullPath', () => {
        const dropdown = findScopedGroupsDropdown();

        expect(dropdown.props('fullPath')).toBe(defaultProvide.assignedPolicyProject.fullPath);
      });
    });

    describe('when assignedPolicyProject is null', () => {
      beforeEach(() => {
        createWrapper({ provide: { assignedPolicyProject: null } });
      });

      it('passes empty string as fullPath', () => {
        const dropdown = findScopedGroupsDropdown();

        expect(dropdown.props('fullPath')).toBe('');
      });
    });

    describe('when assignedPolicyProject has no fullPath', () => {
      beforeEach(() => {
        createWrapper({ provide: { assignedPolicyProject: {} } });
      });

      it('passes empty string as fullPath', () => {
        expect(findScopedGroupsDropdown().props('fullPath')).toBe('');
      });
    });

    describe('when no selectedGroups provided', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('passes empty selected array', () => {
        expect(findScopedGroupsDropdown().props('selected')).toEqual([]);
      });
    });

    it('converts selectedGroups to GraphQL IDs and passes to dropdown', () => {
      createWrapper({ props: { selectedGroups: [{ id: 1 }, { id: 2 }] } });

      expect(findScopedGroupsDropdown().props('selected')).toEqual([
        'gid://gitlab/Group/1',
        'gid://gitlab/Group/2',
      ]);
    });
  });

  describe('event handling', () => {
    beforeEach(() => {
      createWrapper();
    });

    describe('when dropdown select event is triggered', () => {
      const newGroups = [{ id: 1 }];

      beforeEach(async () => {
        await findScopedGroupsDropdown().vm.$emit('select', newGroups);
      });

      it('emits set-groups event', () => {
        expect(wrapper.emitted('set-groups')).toEqual([[[{ id: 1 }]]]);
      });
    });

    it('converts GraphQL IDs back to regular IDs in emitted event', async () => {
      const newGroups = [{ id: 1 }];

      await findScopedGroupsDropdown().vm.$emit('select', newGroups);

      expect(wrapper.emitted('set-groups')[0]).toEqual([[{ id: 1 }]]);
    });

    describe('when no groups are selected', () => {
      beforeEach(async () => {
        await findScopedGroupsDropdown().vm.$emit('select', []);
      });

      it('emits empty array', () => {
        expect(wrapper.emitted('set-groups')[0]).toEqual([[]]);
      });
    });

    it('handles multiple groups selection correctly', () => {
      const newGroups = [{ id: 1 }, { id: 2 }];

      findScopedGroupsDropdown().vm.$emit('select', newGroups);

      expect(wrapper.emitted('set-groups')[0]).toEqual([[{ id: 1 }, { id: 2 }]]);
    });
  });

  describe('component initialization', () => {
    it('initializes dropdown with converted selectedGroups prop', () => {
      const selectedGroups = [{ id: 5 }, { id: 10 }];

      createWrapper({ props: { selectedGroups } });
      const dropdown = findScopedGroupsDropdown();

      expect(dropdown.props('selected')).toEqual(['gid://gitlab/Group/5', 'gid://gitlab/Group/10']);
    });

    it('handles empty selectedGroups prop correctly', () => {
      createWrapper({ props: { selectedGroups: [] } });

      expect(findScopedGroupsDropdown().props('selected')).toEqual([]);
    });
  });
});
