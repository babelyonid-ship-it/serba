import { GlCollapsibleListbox, GlListboxItem } from '@gitlab/ui';
import { mount } from '@vue/test-utils';
import Vue from 'vue';
// eslint-disable-next-line no-restricted-imports
import Vuex from 'vuex';
import Api from '~/api';
import GitlabUserList from '~/feature_flags/components/strategies/gitlab_user_list.vue';
import createStore from '~/feature_flags/store/new';
import { userListStrategy, userList } from '../../mock_data';

jest.mock('~/api');

const DEFAULT_PROPS = {
  strategy: userListStrategy,
};

Vue.use(Vuex);

describe('~/feature_flags/components/strategies/gitlab_user_list.vue', () => {
  let wrapper;

  const factory = (props = {}) =>
    mount(GitlabUserList, {
      store: createStore({ projectId: '1' }),
      propsData: { ...DEFAULT_PROPS, ...props },
    });

  const findDropdown = () => wrapper.findComponent(GlCollapsibleListbox);
  const findGlListboxItem = () => wrapper.findAllComponents(GlListboxItem).at(0);

  describe('with user lists', () => {
    beforeEach(() => {
      Api.searchFeatureFlagUserLists.mockResolvedValue({ data: [userList] });
      wrapper = factory();
    });

    it('shows the input for userListId with the correct value', () => {
      const dropdownWrapper = findDropdown();
      expect(dropdownWrapper.exists()).toBe(true);
      expect(dropdownWrapper.props('toggleText')).toBe(userList.name);
    });

    it('shows a check for the selected list', () => {
      expect(findGlListboxItem().props('isSelected')).toBe(true);
    });

    it('displays the name of the list in the dropdown', () => {
      expect(findGlListboxItem().text()).toBe(userList.name);
    });

    describe('when altering the userListId', () => {
      beforeEach(() => {
        findDropdown().vm.$emit('select', userList.id);
      });

      it('emits a change event', () => {
        expect(wrapper.emitted('change')).toEqual([
          [
            {
              userList,
            },
          ],
        ]);
      });
    });

    describe('when the filter changes', () => {
      beforeEach(() => {
        findDropdown().vm.$emit('search', 'new');
      });

      it('searches the user lists', () => {
        expect(Api.searchFeatureFlagUserLists).toHaveBeenCalledWith('1', 'new');
      });
    });
  });

  describe('without user lists', () => {
    beforeEach(() => {
      Api.searchFeatureFlagUserLists.mockResolvedValue({ data: [] });
      wrapper = factory({ strategy: { ...userListStrategy, userList: null } });
    });

    it('displays a message that there are no user lists', () => {
      expect(wrapper.text()).toContain('There are no configured user lists');
    });

    it('displays a message that no list has been selected', () => {
      expect(findDropdown().text()).toContain('No user list selected');
    });
  });
});
