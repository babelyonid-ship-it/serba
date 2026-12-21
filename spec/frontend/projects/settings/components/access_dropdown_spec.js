import {
  GlSprintf,
  GlDropdown,
  GlDropdownItem,
  GlDropdownSectionHeader,
  GlSearchBoxByType,
} from '@gitlab/ui';
import { last } from 'lodash-es';
import { nextTick } from 'vue';
import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import {
  getMemberRoles,
  getUsers,
  getGroups,
  getDeployKeys,
} from 'ee_else_ce/projects/settings/api/access_dropdown_api';
import AccessDropdown, { i18n } from '~/projects/settings/components/access_dropdown.vue';
import { ACCESS_LEVELS, LEVEL_TYPES } from '~/projects/settings/constants';

jest.mock('ee_else_ce/projects/settings/api/access_dropdown_api', () => ({
  getMemberRoles: jest.fn().mockResolvedValue({
    data: [
      { id: 1, name: 'Lead Developer', base_access_level: 30 },
      { id: 2, name: 'Senior Maintainer', base_access_level: 40 },
    ],
  }),
  getGroups: jest.fn().mockResolvedValue({
    data: [
      { id: 4, name: 'group4' },
      { id: 5, name: 'group5' },
      { id: 6, name: 'group6' },
    ],
  }),
  getUsers: jest.fn().mockResolvedValue({
    data: [
      { id: 7, name: 'user7' },
      { id: 8, name: 'user8' },
      { id: 9, name: 'user9' },
    ],
  }),
  getDeployKeys: jest.fn().mockResolvedValue({
    data: [
      {
        id: 10,
        title: 'key10',
        fingerprint: 'md5-abcdefghijklmnop',
        fingerprint_sha256: 'sha256-abcdefghijklmnop',
        owner: { name: 'user1' },
      },
      {
        id: 11,
        title: 'key11',
        fingerprint_sha256: 'sha256-abcdefghijklmnop',
        owner: { name: 'user2' },
      },
      { id: 12, title: 'key12', fingerprint: 'md5-abcdefghijklmnop', owner: { name: 'user3' } },
    ],
  }),
}));

describe('Access Level Dropdown', () => {
  beforeEach(() => {
    window.gon = { abilities: { adminProject: true } };
  });

  let wrapper;
  const defaultToggleClass = '!gl-text-subtle';
  const mockAccessLevelsData = [
    {
      id: 1,
      text: 'role1',
    },
    {
      id: 2,
      text: 'role2',
    },
    {
      id: 3,
      text: 'role3',
    },
    {
      id: 0,
      text: 'No one',
    },
  ];

  const abilities = {
    adminProject: true,
    updateProtectedBranch: false,
    adminProtectedEnvironments: false,
  };
  const createComponent = ({
    accessLevelsData = mockAccessLevelsData,
    accessLevel = ACCESS_LEVELS.PUSH,
    glAbilities = abilities,
    stubs = {},
    ...optionalProps
  } = {}) => {
    wrapper = shallowMountExtended(AccessDropdown, {
      propsData: {
        accessLevelsData,
        accessLevel,
        ...optionalProps,
      },
      provide: {
        glAbilities,
      },
      stubs: {
        GlSprintf,
        GlDropdown,
        ...stubs,
      },
    });
  };

  const findDropdown = () => wrapper.findComponent(GlDropdown);
  const findDropdownToggleLabel = () => findDropdown().props('text');
  const findAllDropdownItems = () => findDropdown().findAllComponents(GlDropdownItem);
  const findAllDropdownHeaders = () => findDropdown().findAllComponents(GlDropdownSectionHeader);
  const findSearchBox = () => wrapper.findComponent(GlSearchBoxByType);
  const findDeployKeyDropdownItem = () => wrapper.findByTestId('deploy_key-dropdown-item');
  const findMemberRoleDropdownItems = () =>
    wrapper.findAllComponentsByTestId('member-role-dropdown-item');

  const findDropdownItemWithText = (items, text) =>
    items.filter((item) => item.text().includes(text)).at(0);

  const findSelected = (type) =>
    wrapper.findAllComponentsByTestId(`${type}-dropdown-item`).filter((w) => w.props('isChecked'));

  describe('data request', () => {
    describe('when user has a license', () => {
      beforeEach(() => {
        createComponent();
      });

      it('should make an api call for users, groups && deployKeys', () => {
        expect(getUsers).toHaveBeenCalled();
        expect(getGroups).toHaveBeenCalledWith({ withProjectAccess: false });
        expect(getDeployKeys).toHaveBeenCalled();
      });
    });

    describe('withProjectAccess', () => {
      describe('when user has a license', () => {
        beforeEach(() => {
          createComponent({ groupsWithProjectAccess: true });
        });

        it('should make an api call for users, groups && deployKeys', () => {
          expect(getUsers).toHaveBeenCalled();
          expect(getGroups).toHaveBeenCalledWith({ withProjectAccess: true });
          expect(getDeployKeys).toHaveBeenCalled();
        });
      });
    });

    describe('withProtectedBranchesAccess', () => {
      describe('when user has a license', () => {
        beforeEach(() => {
          createComponent({
            groupsWithProjectAccess: true,
            glAbilities: {
              adminProject: false,
              updateProtectedBranch: true,
              adminProtectedEnvironments: false,
            },
          });
        });

        it('should make an api call for users && groups', () => {
          expect(getUsers).toHaveBeenCalled();
          expect(getGroups).toHaveBeenCalledWith({ withProjectAccess: true });
          expect(getDeployKeys).not.toHaveBeenCalled();
        });
      });
    });

    describe('withProtectedEnvironmentsAccess', () => {
      describe('when user has a license', () => {
        beforeEach(() => {
          createComponent({
            groupsWithProjectAccess: true,
            glAbilities: {
              adminProject: false,
              updateProtectedBranch: false,
              adminProtectedEnvironments: true,
            },
          });
        });

        it('should make an api call for users && groups', () => {
          expect(getUsers).toHaveBeenCalled();
          expect(getGroups).toHaveBeenCalledWith({ withProjectAccess: true });
          expect(getDeployKeys).not.toHaveBeenCalled();
        });
      });
    });

    describe('when user does not have a license', () => {
      beforeEach(() => {
        createComponent({ hasLicense: false });
      });

      it('should make an api call for deployKeys but not for users or groups', () => {
        expect(getUsers).not.toHaveBeenCalled();
        expect(getGroups).not.toHaveBeenCalled();
        expect(getDeployKeys).toHaveBeenCalled();
      });
    });

    describe('when search query is updated', () => {
      beforeEach(() => {
        createComponent();
      });

      it('should make api calls', async () => {
        const query = 'root';

        findSearchBox().vm.$emit('input', query);
        await nextTick();
        expect(getUsers).toHaveBeenCalledWith(query);
        expect(getGroups).toHaveBeenCalledWith({ withProjectAccess: false });
        expect(getDeployKeys).toHaveBeenCalledWith(query);
      });
    });
  });

  describe('layout', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('renders headers for each section', () => {
      expect(findAllDropdownHeaders()).toHaveLength(4);
    });

    it('renders dropdown item for each access level type', () => {
      expect(findAllDropdownItems()).toHaveLength(13);
    });

    it.each`
      accessLevel             | shouldRenderDeployKeyItems
      ${ACCESS_LEVELS.PUSH}   | ${true}
      ${ACCESS_LEVELS.CREATE} | ${true}
      ${ACCESS_LEVELS.MERGE}  | ${false}
    `(
      'conditionally renders deploy keys based on access levels',
      async ({ accessLevel, shouldRenderDeployKeyItems }) => {
        createComponent({ accessLevel });
        await waitForPromises();

        expect(findDeployKeyDropdownItem().exists()).toBe(shouldRenderDeployKeyItems);
      },
    );
  });

  describe('toggleLabel', () => {
    describe('when no items selected and custom label provided', () => {
      const customLabel = 'Set the access level';

      beforeEach(() => {
        createComponent({ label: customLabel });
      });

      it('displays it and has default CSS class', () => {
        expect(findDropdownToggleLabel()).toBe(customLabel);
        expect(findDropdown().props('toggleClass')[defaultToggleClass]).toBe(true);
      });
    });

    describe('when the dropdown items are loaded', () => {
      let dropdownItems = [];

      beforeEach(async () => {
        createComponent();
        await waitForPromises();
        dropdownItems = findAllDropdownItems();
      });

      const findItemByNameAndClick = async (name) => {
        findDropdownItemWithText(dropdownItems, name).vm.$emit('click');
        await nextTick();
      };

      describe('when no items selected', () => {
        it('displays a default fallback label and has default CSS class', () => {
          expect(findDropdownToggleLabel()).toBe(i18n.defaultLabel);
          expect(findDropdown().props('toggleClass')[defaultToggleClass]).toBe(true);
        });
      });

      it('displays selected items for each group level', async () => {
        dropdownItems.wrappers.forEach((item) => {
          item.vm.$emit('click');
        });
        await nextTick();
        expect(findDropdownToggleLabel()).toBe('No role, 3 users, 3 deploy keys, 3 groups');
      });

      it('with only role selected displays the role name and has no class applied', async () => {
        await findItemByNameAndClick('role1');
        expect(findDropdownToggleLabel()).toBe('role1');
        expect(findDropdown().props('toggleClass')[defaultToggleClass]).toBe(false);
      });

      it('with only groups selected displays the number of selected groups', async () => {
        await findItemByNameAndClick('group4');
        await findItemByNameAndClick('group5');
        await findItemByNameAndClick('group6');
        expect(findDropdownToggleLabel()).toBe('3 groups');
        expect(findDropdown().props('toggleClass')[defaultToggleClass]).toBe(false);
      });

      it('with only users selected displays the number of selected users', async () => {
        await findItemByNameAndClick('user7');
        await findItemByNameAndClick('user8');
        expect(findDropdownToggleLabel()).toBe('2 users');
        expect(findDropdown().props('toggleClass')[defaultToggleClass]).toBe(false);
      });

      it('with users and groups selected displays the number of selected users & groups', async () => {
        await findItemByNameAndClick('group4');
        await findItemByNameAndClick('group6');
        await findItemByNameAndClick('user7');
        await findItemByNameAndClick('user9');
        expect(findDropdownToggleLabel()).toBe('2 users, 2 groups');
        expect(findDropdown().props('toggleClass')[defaultToggleClass]).toBe(false);
      });

      it('with users and deploy keys selected displays the number of selected users & keys', async () => {
        await findItemByNameAndClick('user8');
        await findItemByNameAndClick('key10');
        await findItemByNameAndClick('key11');
        expect(findDropdownToggleLabel()).toBe('1 user, 2 deploy keys');
        expect(findDropdown().props('toggleClass')[defaultToggleClass]).toBe(false);
      });
    });
  });

  describe('selecting an item', () => {
    it('selects the item on click and deselects on the next click', async () => {
      createComponent();
      await waitForPromises();

      const item = findAllDropdownItems().at(1);
      item.vm.$emit('click');
      await nextTick();
      expect(item.props('isChecked')).toBe(true);
      item.vm.$emit('click');
      await nextTick();
      expect(item.props('isChecked')).toBe(false);
    });

    it('emits a formatted update on selection', async () => {
      // ids: the items appear in that order in the dropdown
      // 1 2 3 - roles
      // 4 5 6 - groups
      // 7 8 9 - users
      // 10 11 12 - deploy_keys
      // we set 2 from each group as preselected. Then for the sake of the test deselect one, leave one as-is
      // and select a new one from the group.
      // Preselected items should have `id` along with `user_id/group_id/access_level/deplo_key_id`.
      // Items to be removed from previous selection will have `_deploy` flag set to true
      // Newly selected items will have only `user_id/group_id/access_level/deploy_key_id` (depending on their type);
      const preselectedItems = [
        { id: 112, type: 'role', access_level: 2 },
        { id: 113, type: 'role', access_level: 3 },
        { id: 115, type: 'group', group_id: 5 },
        { id: 116, type: 'group', group_id: 6 },
        { id: 118, type: 'user', user_id: 8, name: 'user8' },
        { id: 119, type: 'user', user_id: 9, name: 'user9' },
        { id: 121, type: 'deploy_key', deploy_key_id: 11 },
        { id: 122, type: 'deploy_key', deploy_key_id: 12 },
      ];

      createComponent({ preselectedItems });
      await waitForPromises();
      const dropdownItems = findAllDropdownItems();
      // select new item from each group
      findDropdownItemWithText(dropdownItems, 'role1').vm.$emit('click');
      findDropdownItemWithText(dropdownItems, 'group4').vm.$emit('click');
      findDropdownItemWithText(dropdownItems, 'user7').vm.$emit('click');
      findDropdownItemWithText(dropdownItems, 'key10').vm.$emit('click');
      // deselect one item from each group
      findDropdownItemWithText(dropdownItems, 'role2').vm.$emit('click');
      findDropdownItemWithText(dropdownItems, 'group5').vm.$emit('click');
      findDropdownItemWithText(dropdownItems, 'user8').vm.$emit('click');
      findDropdownItemWithText(dropdownItems, 'key11').vm.$emit('click');

      expect(last(wrapper.emitted('select'))[0]).toStrictEqual([
        { access_level: 1 },
        { id: 112, access_level: 2, _destroy: true },
        { id: 113, access_level: 3 },
        { group_id: 4 },
        { id: 115, group_id: 5, _destroy: true },
        { id: 116, group_id: 6 },
        { user_id: 7 },
        { id: 118, user_id: 8, _destroy: true },
        { id: 119, user_id: 9 },
        { deploy_key_id: 10 },
        { id: 121, deploy_key_id: 11, _destroy: true },
        { id: 122, deploy_key_id: 12 },
      ]);
    });
  });

  describe('choosing "No one"', () => {
    const noOne = 'No one';

    it('discards the other selected roles on selection', async () => {
      createComponent();
      await waitForPromises();
      const dropdownItems = findAllDropdownItems();

      findDropdownItemWithText(dropdownItems, 'role1').vm.$emit('click');
      findDropdownItemWithText(dropdownItems, 'role2').vm.$emit('click');
      findDropdownItemWithText(dropdownItems, noOne).vm.$emit('click');
      await nextTick();

      expect(last(wrapper.emitted('select'))[0]).toStrictEqual([{ access_level: 0 }]);
      expect(findDropdownToggleLabel()).toBe(noOne);
    });

    it('marks preselected roles for removal', async () => {
      createComponent({ preselectedItems: [{ id: 112, type: 'role', access_level: 2 }] });
      await waitForPromises();

      findDropdownItemWithText(findAllDropdownItems(), noOne).vm.$emit('click');

      expect(last(wrapper.emitted('select'))[0]).toStrictEqual([
        { access_level: 0 },
        { id: 112, access_level: 2, _destroy: true },
      ]);
    });

    it('is unselected by choosing a role afterwards', async () => {
      createComponent();
      await waitForPromises();
      const dropdownItems = findAllDropdownItems();

      findDropdownItemWithText(dropdownItems, noOne).vm.$emit('click');
      findDropdownItemWithText(dropdownItems, 'role1').vm.$emit('click');

      expect(last(wrapper.emitted('select'))[0]).toStrictEqual([{ access_level: 1 }]);
    });
  });

  describe('Handling preselected items', () => {
    const preselectedItems = [
      { id: 112, type: 'role', access_level: 2 },
      { id: 115, type: 'group', group_id: 5 },
      { id: 118, type: 'user', user_id: 8, name: 'user2' },
      { id: 121, type: 'deploy_key', deploy_key_id: 11 },
      { id: 122, type: 'deploy_key', deploy_key_id: 12 },
    ];

    beforeEach(async () => {
      createComponent({ preselectedItems });
      await waitForPromises();
    });

    it('should set selected roles as intersection between the server response and preselected', () => {
      const selectedRoles = findSelected(LEVEL_TYPES.ROLE);
      expect(selectedRoles).toHaveLength(1);
      expect(selectedRoles.at(0).text()).toBe('role2');
    });

    it('should set selected groups as intersection between the server response and preselected', () => {
      const selectedGroups = findSelected(LEVEL_TYPES.GROUP);
      expect(selectedGroups).toHaveLength(1);
      expect(selectedGroups.at(0).text()).toBe('group5');
    });

    it('should set selected users to all preselected mapping `user_id` to `id`', () => {
      const selectedUsers = findSelected(LEVEL_TYPES.USER);
      expect(selectedUsers).toHaveLength(1);
      expect(selectedUsers.at(0).text()).toBe('user2');
    });

    it('moves a preselected user to the top of the users section without duplicating it', () => {
      const users = wrapper.findAllComponentsByTestId('user-dropdown-item');

      expect(users).toHaveLength(3);
      expect(users.at(0).text()).toBe('user2');
      expect(users.at(0).props('isChecked')).toBe(true);
    });

    it('prepends a preselected user missing from the server response to the users section', async () => {
      createComponent({
        preselectedItems: [{ id: 119, type: 'user', user_id: 99, name: 'user99' }],
      });
      await waitForPromises();
      const users = wrapper.findAllComponentsByTestId('user-dropdown-item');

      expect(users).toHaveLength(4);
      expect(users.at(0).text()).toBe('user99');
      expect(users.at(0).props('isChecked')).toBe(true);
    });

    it('should set selected deploy keys as intersection between the server response and preselected mapping some keys', () => {
      const selectedDeployKeys = findSelected(LEVEL_TYPES.DEPLOY_KEY);
      expect(selectedDeployKeys).toHaveLength(2);
      expect(selectedDeployKeys.at(0).text()).toContain('key11 (sha256-abcdefg...)');
      expect(selectedDeployKeys.at(1).text()).toContain('key12 (md5-abcdefghij...)');
    });
  });

  describe('handling two-way data binding', () => {
    it('emits a formatted update on selection', async () => {
      createComponent();
      await waitForPromises();
      const dropdownItems = findAllDropdownItems();
      // select new item from each group
      findDropdownItemWithText(dropdownItems, 'role1').vm.$emit('click');
      findDropdownItemWithText(dropdownItems, 'group4').vm.$emit('click');
      findDropdownItemWithText(dropdownItems, 'user7').vm.$emit('click');
      findDropdownItemWithText(dropdownItems, 'key10').vm.$emit('click');

      await wrapper.setProps({ items: [{ user_id: 7 }] });

      const selectedUsers = findSelected(LEVEL_TYPES.USER);
      expect(selectedUsers).toHaveLength(1);
      expect(selectedUsers.at(0).text()).toBe('user7');

      const selectedRoles = findSelected(LEVEL_TYPES.ROLE);
      expect(selectedRoles).toHaveLength(0);

      const selectedGroups = findSelected(LEVEL_TYPES.GROUP);
      expect(selectedGroups).toHaveLength(0);

      const selectedDeployKeys = findSelected(LEVEL_TYPES.DEPLOY_KEY);
      expect(selectedDeployKeys).toHaveLength(0);
    });
  });

  describe('on dropdown open', () => {
    const focusInput = jest.fn();

    beforeEach(() => {
      createComponent({
        stubs: {
          GlSearchBoxByType: stubComponent(GlSearchBoxByType, {
            methods: { focusInput },
          }),
        },
      });
    });

    it('should set the search input focus', () => {
      findDropdown().vm.$emit('shown');

      expect(focusInput).toHaveBeenCalled();
    });
  });

  describe('on dropdown close', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('keeps the dropdown open after an item click', () => {
      const hideEvent = { preventDefault: jest.fn() };

      findAllDropdownItems().at(1).vm.$emit('click');
      findDropdown().vm.$emit('hide', hideEvent);

      expect(hideEvent.preventDefault).toHaveBeenCalled();
    });

    describe('when the hide does not follow an item click', () => {
      beforeEach(() => {
        findAllDropdownItems().at(1).vm.$emit('click');
        findDropdown().vm.$emit('hide', { preventDefault: jest.fn() });
      });

      it('closes', () => {
        const hideEvent = { preventDefault: jest.fn() };

        findDropdown().vm.$emit('hide', hideEvent);

        expect(hideEvent.preventDefault).not.toHaveBeenCalled();
      });
    });

    it('should emit `hidden` event with dropdown selection', () => {
      findAllDropdownItems().at(1).vm.$emit('click');

      findDropdown().vm.$emit('hidden');
      expect(wrapper.emitted('hidden')[0][0]).toStrictEqual([{ access_level: 2 }]);
    });
  });

  describe('when no license and accessLevel is MERGE', () => {
    beforeEach(async () => {
      createComponent({ hasLicense: false, accessLevel: ACCESS_LEVELS.MERGE });
      await waitForPromises();
    });

    it('dropdown is single-select', () => {
      const dropdownItems = findAllDropdownItems();

      findDropdownItemWithText(dropdownItems, mockAccessLevelsData[0].text).vm.$emit('click');
      findDropdownItemWithText(dropdownItems, mockAccessLevelsData[1].text).vm.$emit('click');

      expect(wrapper.emitted('select')[1]).toHaveLength(1);
    });
  });

  describe('custom roles section', () => {
    describe('when enabled for the group context', () => {
      beforeEach(async () => {
        createComponent({ showCustomRoles: true, accessLevel: ACCESS_LEVELS.MERGE });
        await waitForPromises();
      });

      it('renders the custom roles section', () => {
        expect(getMemberRoles).toHaveBeenCalled();
        expect(findMemberRoleDropdownItems()).toHaveLength(2);
        expect(findMemberRoleDropdownItems().at(0).text()).toBe('Lead Developer');
      });

      it('toggles the checked state of a custom role on click', async () => {
        const role = findMemberRoleDropdownItems().at(0);
        role.vm.$emit('click');
        await nextTick();
        expect(role.props('isChecked')).toBe(true);

        role.vm.$emit('click');
        await nextTick();
        expect(role.props('isChecked')).toBe(false);
      });

      describe('when a custom role is selected', () => {
        beforeEach(() => {
          findMemberRoleDropdownItems().at(0).vm.$emit('click');
        });

        it('emits the selection with member_role_id', () => {
          expect(last(wrapper.emitted('select'))[0]).toContainEqual({ member_role_id: 1 });
        });
      });

      describe('when building the selection', () => {
        beforeEach(async () => {
          // A member role row also carries an access_level; setDataForSave must classify
          // it as a custom role, not a plain role. The items watcher only fires on change,
          // so update the prop after mount to exercise it.
          await wrapper.setProps({ items: [{ member_role_id: 1, access_level: 30 }] });
        });

        it('prioritises member_role_id over access_level', () => {
          expect(findDropdownToggleLabel()).toBe('1 custom role');
        });
      });
    });

    describe('when showCustomRoles is false', () => {
      beforeEach(async () => {
        createComponent({ showCustomRoles: false, accessLevel: ACCESS_LEVELS.MERGE });
        await waitForPromises();
      });

      it('does not render or fetch custom roles', () => {
        expect(getMemberRoles).not.toHaveBeenCalled();
        expect(findMemberRoleDropdownItems()).toHaveLength(0);
      });
    });

    describe('with a non-branch access level', () => {
      beforeEach(async () => {
        createComponent({ showCustomRoles: true, accessLevel: ACCESS_LEVELS.CREATE });
        await waitForPromises();
      });

      it('does not render custom roles', () => {
        expect(getMemberRoles).not.toHaveBeenCalled();
        expect(findMemberRoleDropdownItems()).toHaveLength(0);
      });
    });

    describe('without a license', () => {
      beforeEach(async () => {
        createComponent({
          showCustomRoles: true,
          accessLevel: ACCESS_LEVELS.MERGE,
          hasLicense: false,
        });
        await waitForPromises();
      });

      it('does not render custom roles', () => {
        expect(getMemberRoles).not.toHaveBeenCalled();
        expect(findMemberRoleDropdownItems()).toHaveLength(0);
      });
    });

    describe('with a preselected custom role', () => {
      beforeEach(async () => {
        createComponent({
          showCustomRoles: true,
          accessLevel: ACCESS_LEVELS.MERGE,
          preselectedItems: [{ type: LEVEL_TYPES.MEMBER_ROLE, member_role_id: 1 }],
        });
        await waitForPromises();
      });

      it('preselects the custom role and shows it in the toggle label', () => {
        expect(findMemberRoleDropdownItems().at(0).props('isChecked')).toBe(true);
        expect(findDropdownToggleLabel()).toBe('1 custom role');
      });
    });
  });

  describe('section expansion observation', () => {
    const setupFixture = (isExpanded = false) => {
      setHTMLFixture(`<div id="test-section" class="${isExpanded ? 'expanded' : ''}"></div>`);
      createComponent({ sectionSelector: '#test-section' });
      return nextTick();
    };

    afterEach(() => resetHTMLFixture());

    describe('when the section is already expanded', () => {
      beforeEach(() => setupFixture(true));

      it('calls getData', () => {
        expect(getUsers).toHaveBeenCalled();
        expect(getGroups).toHaveBeenCalled();
        expect(getDeployKeys).toHaveBeenCalled();
      });
    });

    describe('when the section is not expanded yet', () => {
      beforeEach(() => setupFixture());

      it('observes section expansion and calls getData once the section expands', async () => {
        expect(getUsers).not.toHaveBeenCalled();
        expect(getGroups).not.toHaveBeenCalled();
        expect(getDeployKeys).not.toHaveBeenCalled();

        document.getElementById('test-section').classList.add('expanded');
        await nextTick();

        expect(getUsers).toHaveBeenCalled();
        expect(getGroups).toHaveBeenCalled();
        expect(getDeployKeys).toHaveBeenCalled();
      });
    });

    describe('when sectionSelector is not provided', () => {
      beforeEach(() => {
        createComponent({ sectionSelector: null });
      });

      it('does not observe section expansion', () => {
        expect(getUsers).toHaveBeenCalled();
        expect(getGroups).toHaveBeenCalled();
        expect(getDeployKeys).toHaveBeenCalled();
      });
    });
  });
});
