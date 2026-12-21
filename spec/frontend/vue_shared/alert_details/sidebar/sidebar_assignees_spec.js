import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlAvatar, GlCollapsibleListbox } from '@gitlab/ui';
import MockAdapter from 'axios-mock-adapter';
import { HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import axios from '~/lib/utils/axios_utils';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SidebarAssignee from '~/vue_shared/alert_details/components/sidebar/sidebar_assignee.vue';
import SidebarAssignees from '~/vue_shared/alert_details/components/sidebar/sidebar_assignees.vue';
import AlertSetAssignees from '~/vue_shared/alert_details/graphql/mutations/alert_set_assignees.mutation.graphql';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { useConfigurePathHelpers } from 'helpers/configure_path_helpers';
import mockAlerts from '../mocks/alerts.json';

const mockAlert = mockAlerts[0];

describe('Alert Details Sidebar Assignees', () => {
  let wrapper;
  let requestHandlers;
  let mock;

  const mockPath = '/-/autocomplete/users.json';
  const mockUrlRoot = '/gitlab';
  const expectedUrl = `${mockUrlRoot}${mockPath}`;

  const mockUsers = [
    {
      avatar_url:
        'https://www.gravatar.com/avatar/e64c7d89f26bd1972efa854d13d7dd61?s=80&d=identicon',
      id: 1,
      name: 'User 1',
      username: 'root',
      webUrl: 'https://gitlab:3443/root',
    },
    {
      avatar_url:
        'https://www.gravatar.com/avatar/e64c7d89f26bd1972efa854d13d7dd61?s=80&d=identicon',
      id: 2,
      name: 'User 2',
      username: 'not-root',
      webUrl: 'https://gitlab:3443/non-root',
    },
  ];

  const findAssigned = () => wrapper.findByTestId('assigned-users');
  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findEditButton = () => wrapper.findComponentByTestId('edit-button');
  const findUnassigned = () => wrapper.findComponentByTestId('unassigned-users');

  const mockDefaultHandler = (errors = []) =>
    jest.fn().mockResolvedValue({
      data: {
        issuableSetAssignees: {
          errors,
          issuable: {
            id: 'id',
            iid: 'iid',
            assignees: {
              nodes: [],
            },
            notes: {
              nodes: [],
            },
          },
        },
      },
    });
  const createMockApolloProvider = (handlers) => {
    Vue.use(VueApollo);
    requestHandlers = handlers;

    return createMockApollo([[AlertSetAssignees, handlers]]);
  };

  function createComponent({
    props,
    handlers = mockDefaultHandler(),
    mountFn = shallowMountExtended,
  } = {}) {
    wrapper = mountFn(SidebarAssignees, {
      apolloProvider: createMockApolloProvider(handlers),
      propsData: {
        alert: { ...mockAlert },
        ...props,
        projectPath: 'projectPath',
        projectId: '1',
      },
    });
  }

  useConfigurePathHelpers(mockUrlRoot);

  beforeEach(() => {
    mock = new MockAdapter(axios);

    mock.onGet(expectedUrl).reply(HTTP_STATUS_OK, mockUsers);
    createComponent({
      props: { alert: mockAlert },
    });
  });

  it('renders a listbox with an unassigned option and an assignee group', async () => {
    await waitForPromises();

    expect(findListbox().props()).toMatchObject({
      selected: '',
      searchable: true,
      headerText: 'Select assignees',
      toggleText: 'Select assignee',
      positioningStrategy: 'fixed',
    });
    expect(findListbox().props('items')).toEqual([
      {
        text: 'Unassigned',
        textSrOnly: true,
        options: [{ value: '', text: 'Unassigned' }],
      },
      {
        text: 'Assignee',
        options: mockUsers.map((user) => ({
          value: user.username,
          text: user.name,
          user: { ...user, active: false },
        })),
      },
    ]);
  });

  it('renders users with the assignee item', async () => {
    createComponent({ mountFn: mountExtended });
    await waitForPromises();

    expect(wrapper.findAllComponents(SidebarAssignee)).toHaveLength(mockUsers.length);
    expect(wrapper.findAllComponents(SidebarAssignee).at(0).props('user')).toMatchObject(
      mockUsers[0],
    );
  });

  it('is hidden until the edit button is clicked', async () => {
    expect(findListbox().classes()).toContain('gl-hidden');

    await findEditButton().vm.$emit('click');

    expect(findListbox().classes()).not.toContain('gl-hidden');
  });

  describe('when the edit button is clicked', () => {
    beforeEach(async () => {
      createComponent({ mountFn: mountExtended });
      await waitForPromises();
    });

    it('opens the listbox', async () => {
      const toggle = findListbox().find('button[aria-haspopup]');
      expect(toggle.attributes('aria-expanded')).toBe('false');

      await findEditButton().trigger('click');
      await waitForPromises();

      expect(findListbox().classes()).not.toContain('gl-hidden');
      expect(toggle.attributes('aria-expanded')).toBe('true');
    });
  });

  describe('when the listbox is closed', () => {
    beforeEach(async () => {
      await findEditButton().vm.$emit('click');
      await findListbox().vm.$emit('hidden');
    });

    it('hides the listbox', () => {
      expect(findListbox().classes()).toContain('gl-hidden');
    });
  });

  describe('when the listbox search changes', () => {
    beforeEach(async () => {
      await waitForPromises();
      findListbox().vm.$emit('search', ' not-root ');
      jest.advanceTimersByTime(250);
      await waitForPromises();
    });

    it('searches users', () => {
      expect(mock.history.get.at(-1).params).toMatchObject({ search: 'not-root' });
    });
  });

  it('calls `AlertSetAssignees` mutation and variables containing `iid`, `assigneeUsernames`, & `projectPath`', async () => {
    await waitForPromises();
    findListbox().vm.$emit('select', 'root');

    expect(requestHandlers).toHaveBeenCalledWith({
      iid: '1527542',
      assigneeUsernames: ['root'],
      fullPath: 'projectPath',
    });
  });

  describe('when request contains error messages', () => {
    beforeEach(async () => {
      createComponent({
        handlers: mockDefaultHandler(['There was a problem for sure.']),
      });
      await waitForPromises();

      findListbox().vm.$emit('select', 'root');

      await waitForPromises();
    });

    it('emits an error', () => {
      expect(wrapper.emitted('alert-error')).toHaveLength(1);
    });
  });

  describe('when the unassigned option is selected', () => {
    beforeEach(async () => {
      createComponent({ props: { alert: mockAlerts[1] } });
      await waitForPromises();
      findListbox().vm.$emit('select', '');
    });

    it('unassigns', () => {
      expect(requestHandlers).toHaveBeenCalledWith({
        iid: mockAlerts[1].iid,
        assigneeUsernames: [''],
        fullPath: 'projectPath',
      });
    });
  });

  describe('for an alert with no assignee', () => {
    it('shows the "assign yourself" option', () => {
      expect(findUnassigned().text()).toBe('assign yourself');
    });
  });

  describe('when "assign yourself" is clicked', () => {
    beforeEach(() => {
      gon.current_username = 'current-user';
      findUnassigned().vm.$emit('click');
    });

    it('assigns the current user', () => {
      expect(requestHandlers).toHaveBeenCalledWith({
        iid: '1527542',
        assigneeUsernames: ['current-user'],
        fullPath: 'projectPath',
      });
    });
  });

  describe('when a user is set', () => {
    beforeEach(() => {
      createComponent({
        props: { alert: mockAlerts[1] },
      });
    });

    it('shows a user avatar, username and full name', () => {
      expect(findAssigned().findComponent(GlAvatar).props('src')).toBe('/url');
      expect(findAssigned().find('.dropdown-menu-user-full-name').text()).toBe('root');
      expect(findAssigned().find('.dropdown-menu-user-username').text()).toBe('@root');
    });
  });
});
