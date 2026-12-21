import { GlAvatar, GlIcon } from '@gitlab/ui';
import { mount } from '@vue/test-utils';
import { trimText } from 'helpers/text_helper';
import UsersMockHelper from 'helpers/user_mock_data_helper';
import Assignee from '~/sidebar/components/assignees/assignees.vue';
import AssigneeAvatarLink from '~/sidebar/components/assignees/assignee_avatar_link.vue';
import CollapsedAssigneeList from '~/sidebar/components/assignees/collapsed_assignee_list.vue';
import UsersMock from '../../mock_data';

describe('Assignee component', () => {
  const getDefaultProps = () => ({
    rootPath: 'http://localhost:3000',
    users: [],
    editable: false,
  });
  let wrapper;

  const createWrapper = (propsData = getDefaultProps()) => {
    wrapper = mount(Assignee, {
      propsData,
    });
  };

  const findAllAvatarLinks = () => wrapper.findAllComponents(AssigneeAvatarLink);
  const findComponentTextNoUsers = () => wrapper.find('[data-testid="no-value"]');
  const findCollapsedChildren = () => wrapper.findAll('.sidebar-collapsed-icon > *');

  describe('No assignees/users', () => {
    describe('collapsed assignee list', () => {
      let collapsedChildren;
      let userIcon;

      beforeEach(() => {
        createWrapper();
        collapsedChildren = findCollapsedChildren();
        userIcon = collapsedChildren.at(0).findComponent(GlIcon);
      });

      it('displays no assignee icon', () => {
        expect(collapsedChildren).toHaveLength(1);
        expect(collapsedChildren.at(0).attributes('aria-label')).toBe('None');
        expect(userIcon.exists()).toBe(true);
        expect(userIcon.props('name')).toBe('user');
      });
    });

    describe('when no users are assigned and the issue is read-only', () => {
      let componentTextNoUsers;

      beforeEach(() => {
        createWrapper();
        componentTextNoUsers = trimText(findComponentTextNoUsers().text());
      });

      it('displays only "None"', () => {
        expect(componentTextNoUsers).toBe('None');
        expect(componentTextNoUsers).not.toContain('assign yourself');
      });
    });

    describe('when no users are assigned and the issue can be edited', () => {
      let componentTextNoUsers;

      beforeEach(() => {
        createWrapper({
          ...getDefaultProps(),
          editable: true,
        });
        componentTextNoUsers = trimText(findComponentTextNoUsers().text());
      });

      it('displays "None" with an "assign yourself" link', () => {
        expect(componentTextNoUsers).toContain('None');
        expect(componentTextNoUsers).toContain('assign yourself');
      });
    });

    describe('when "assign yourself" is clicked', () => {
      beforeEach(async () => {
        createWrapper({
          ...getDefaultProps(),
          editable: true,
        });
        await wrapper.find('[data-testid="assign-yourself"]').trigger('click');
      });

      it('emits the assign-self event', () => {
        expect(wrapper.emitted('assign-self')).toHaveLength(1);
      });
    });
  });

  describe('One assignee/user', () => {
    describe('collapsed assignee list', () => {
      let collapsedChildren;
      let assignee;

      beforeEach(() => {
        createWrapper({
          ...getDefaultProps(),
          users: [UsersMock.user],
        });
        collapsedChildren = findCollapsedChildren();
        assignee = collapsedChildren.at(0);
      });

      it('displays one assignee icon', () => {
        expect(collapsedChildren).toHaveLength(1);
        expect(assignee.findComponent(GlAvatar).props('src')).toBe(UsersMock.user.avatar);

        expect(trimText(assignee.find('.author').text())).toBe(UsersMock.user.name);
      });
    });
  });

  describe('Two or more assignees/users', () => {
    describe('collapsed assignee list', () => {
      it('displays two assignee icons', () => {
        const users = UsersMockHelper.createNumberRandomUsers(2);
        createWrapper({
          ...getDefaultProps(),
          users,
        });

        const collapsedChildren = findCollapsedChildren();

        expect(collapsedChildren).toHaveLength(2);

        const first = collapsedChildren.at(0);

        expect(first.findComponent(GlAvatar).props('src')).toBe(users[0].avatar_url);

        expect(trimText(first.find('.author').text())).toBe(users[0].name);

        const second = collapsedChildren.at(1);

        expect(second.findComponent(GlAvatar).props('src')).toBe(users[1].avatar_url);

        expect(trimText(second.find('.author').text())).toBe(users[1].name);
      });

      it('displays one assignee icon and counter', () => {
        const users = UsersMockHelper.createNumberRandomUsers(3);
        createWrapper({
          ...getDefaultProps(),
          users,
        });

        const collapsedChildren = findCollapsedChildren();

        expect(collapsedChildren).toHaveLength(2);

        const first = collapsedChildren.at(0);

        expect(first.findComponent(GlAvatar).props('src')).toBe(users[0].avatar_url);

        expect(trimText(first.find('.author').text())).toBe(users[0].name);

        const second = collapsedChildren.at(1);

        expect(trimText(second.find('.avatar-counter').text())).toBe('+2');
      });
    });

    it('Shows two assignees', () => {
      const users = UsersMockHelper.createNumberRandomUsers(2);
      createWrapper({
        ...getDefaultProps(),
        users,
        editable: true,
      });

      expect(findAllAvatarLinks()).toHaveLength(users.length);
      expect(wrapper.find('[data-testid="user-list-more"]').exists()).toBe(false);
    });

    it('shows sorted assignee where "can merge" users are sorted first', () => {
      const users = UsersMockHelper.createNumberRandomUsers(3);
      users[0].can_merge = false;
      users[1].can_merge = false;
      users[2].can_merge = true;

      createWrapper({
        ...getDefaultProps(),
        users,
        editable: true,
      });

      expect(wrapper.findComponent(CollapsedAssigneeList).props('users')[0]).toEqual(
        expect.objectContaining({
          can_merge: true,
        }),
      );
    });

    it('passes the sorted assignees to the uncollapsed-assignee-list', () => {
      const users = UsersMockHelper.createNumberRandomUsers(3);
      users[0].can_merge = false;
      users[1].can_merge = false;
      users[2].can_merge = true;

      createWrapper({
        ...getDefaultProps(),
        users,
      });

      const userItems = findAllAvatarLinks();

      expect(userItems).toHaveLength(3);
      expect(userItems.at(0).attributes()).toMatchObject({
        'data-user-id': `${users[2].id}`,
        'data-username': users[2].username,
      });
    });

    it('passes the sorted assignees to the collapsed-assignee-list', () => {
      const users = UsersMockHelper.createNumberRandomUsers(3);
      users[0].can_merge = false;
      users[1].can_merge = false;
      users[2].can_merge = true;

      createWrapper({
        ...getDefaultProps(),
        users,
      });

      const collapsedButton = wrapper.find('.sidebar-collapsed-user button');

      expect(trimText(collapsedButton.text())).toBe(users[2].name);
    });
  });
});
