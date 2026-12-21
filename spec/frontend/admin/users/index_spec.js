import { findByRole } from '@testing-library/dom';
import { createWrapper } from '@vue/test-utils';
import {
  initAdminUsersApp,
  initAdminUserActions,
  initRemoveFromOrganizationModal,
} from '~/admin/users';
import eventHub, {
  EVENT_OPEN_REMOVE_FROM_ORGANIZATION_MODAL,
} from '~/admin/users/components/modals/remove_from_organization_modal_event_hub';
import { unmountVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import AdminUsersApp from '~/admin/users/components/app.vue';
import UserActions from '~/admin/users/components/user_actions.vue';
import { users, user, paths } from './mock_data';

describe('initAdminUsersApp', () => {
  let wrapper;
  let el;

  const findApp = () => wrapper.findComponent(AdminUsersApp);

  beforeEach(() => {
    el = document.createElement('div');
    el.id = 'js-admin-users-app';
    el.dataset.users = JSON.stringify(users);
    el.dataset.paths = JSON.stringify(paths);
    document.body.appendChild(el);
  });

  afterEach(() => {
    document.body.innerHTML = '';
    el = null;
  });

  it('parses and passes props', () => {
    wrapper = createWrapper(initAdminUsersApp());

    expect(findApp().props()).toMatchObject({
      users,
      paths,
      organizationId: null,
    });
  });

  describe('when organizationId is given', () => {
    beforeEach(() => {
      wrapper = createWrapper(initAdminUsersApp(1));
    });

    it('passes it to the app', () => {
      expect(findApp().props('organizationId')).toBe(1);
    });
  });

  describe('when the element is missing', () => {
    beforeEach(() => {
      el.remove();
    });

    it('does not mount', () => {
      expect(initAdminUsersApp()).toBe(false);
    });
  });
});

describe('initAdminUserActions', () => {
  let wrapper;
  let el;

  const findUserActions = () => wrapper.findComponent(UserActions);

  beforeEach(() => {
    el = document.createElement('div');
    el.dataset.user = JSON.stringify(user);
    el.dataset.paths = JSON.stringify(paths);
    document.body.appendChild(el);

    wrapper = createWrapper(initAdminUserActions(el));
  });

  afterEach(() => {
    el = null;
  });

  it('parses and passes props', () => {
    expect(findUserActions().props()).toMatchObject({
      user,
      paths,
    });
  });
});

describe('initRemoveFromOrganizationModal', () => {
  let app;

  afterEach(() => {
    unmountVueApp(app);
    document.body.innerHTML = '';
  });

  describe('when the open event is emitted', () => {
    beforeEach(() => {
      app = initRemoveFromOrganizationModal();

      eventHub.$emit(EVENT_OPEN_REMOVE_FROM_ORGANIZATION_MODAL, {
        username: user.username,
        userId: user.id,
        organizationUserGid: 'gid://gitlab/Organizations::OrganizationUser/1',
      });
    });

    it('opens the modal', async () => {
      expect(
        await findByRole(document.body, 'dialog', { name: `Remove user ${user.username}` }),
      ).toBeVisible();
    });
  });
});
