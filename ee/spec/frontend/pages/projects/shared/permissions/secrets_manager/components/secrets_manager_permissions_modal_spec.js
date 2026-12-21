import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlCollapsibleListbox, GlDatepicker, GlFormGroup, GlModal } from '@gitlab/ui';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import { createAlert } from '~/alert';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { ALERT_CONTAINER_SELECTOR } from 'ee/pages/projects/shared/permissions/secrets_manager/constants';
import PermissionsModal from 'ee/pages/projects/shared/permissions/secrets_manager/components/secrets_manager_permissions_modal.vue';
import createSecretsPermissionMutation from 'ee/pages/projects/shared/permissions/secrets_manager/graphql/create_secrets_permission.mutation.graphql';
import createGroupSecretsPermissionMutation from 'ee/pages/projects/shared/permissions/secrets_manager/graphql/create_group_secrets_permission.mutation.graphql';
import searchProjectMembersQuery from '~/graphql_shared/queries/project_user_members_search.query.graphql';
import groupUsersSearchQuery from '~/graphql_shared/queries/group_users_search.query.graphql';
import { SECRETS_MANAGER_PERMISSIONS_CONTEXT_CONFIG } from 'ee/pages/projects/shared/permissions/secrets_manager/context_config';
import { ENTITY_PROJECT, ENTITY_GROUP } from 'ee/ci/secrets/constants';
import {
  mockCreatePermissionResponse,
  mockCreatePermissionErrorResponse,
  mockCreateGroupPermissionResponse,
  mockCreateGroupPermissionErrorResponse,
  mockGroupMembersQueryResponse,
  mockProjectMembersQueryResponse,
} from '../mock_data';

jest.mock('~/alert');

const mockToastShow = jest.fn();
const RENDER_SLOT = '<div><slot></slot></div>';
Vue.use(VueApollo);

describe('SecretsManagerPermissionsModal', () => {
  let wrapper;
  let mockApollo;
  let mockCreatePermission;
  let mockMemberSearchQuery;

  const contextConfigs = [
    {
      context: 'project',
      fullPath: '/path/to/project',
      mutation: createSecretsPermissionMutation,
      memberSearchQuery: searchProjectMembersQuery,
      mockSuccessResponse: mockCreatePermissionResponse,
      mockErrorResponse: mockCreatePermissionErrorResponse,
      mockMemberSearchQueryResponse: mockProjectMembersQueryResponse,
      relations: SECRETS_MANAGER_PERMISSIONS_CONTEXT_CONFIG[ENTITY_PROJECT].searchMembers.relations,
    },
    {
      context: 'group',
      fullPath: '/path/to/group',
      mutation: createGroupSecretsPermissionMutation,
      memberSearchQuery: groupUsersSearchQuery,
      mockSuccessResponse: mockCreateGroupPermissionResponse,
      mockErrorResponse: mockCreateGroupPermissionErrorResponse,
      mockMemberSearchQueryResponse: mockGroupMembersQueryResponse,
      relations: SECRETS_MANAGER_PERMISSIONS_CONTEXT_CONFIG[ENTITY_GROUP].searchMembers.relations,
    },
  ];

  const createComponent = ({
    permissionCategory = null,
    context = 'project',
    mountFn = shallowMountExtended,
  } = {}) => {
    const config = contextConfigs.find((c) => c.context === context);

    mockApollo = createMockApollo([
      [config.mutation, mockCreatePermission],
      [config.memberSearchQuery, mockMemberSearchQuery],
    ]);

    wrapper = mountFn(PermissionsModal, {
      apolloProvider: mockApollo,
      propsData: {
        permissionCategory,
        fullPath: config.fullPath,
        projectId: 123,
        context,
      },
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
      stubs:
        mountFn === mountExtended
          ? { GlModal: stubComponent(GlModal, { template: RENDER_SLOT }) }
          : {},
      mocks: {
        $toast: { show: mockToastShow },
      },
    });
  };

  const findDatepicker = () => wrapper.findComponent(GlDatepicker);
  const findReadMetadataCheckbox = () => wrapper.findComponentByTestId('read-metadata-checkbox');
  const findReadValueCheckbox = () => wrapper.findComponentByTestId('read-value-checkbox');
  const findDeleteCheckbox = () => wrapper.findComponentByTestId('delete-checkbox');
  const findCreateCheckbox = () => wrapper.findComponentByTestId('create-checkbox');
  const findUpdateCheckbox = () => wrapper.findComponentByTestId('update-checkbox');
  const findTooltipIcon = () => wrapper.findByTestId('read-details-tooltip-icon');
  const findScopesFormGroup = () =>
    wrapper.findAllComponents(GlFormGroup).wrappers.find((w) => w.props('label') === 'Scopes');
  const findModal = () => wrapper.findComponent(GlModal);
  const findPrincipalField = () => wrapper.findComponent(GlCollapsibleListbox);

  const inputRequiredFields = async (selectedItem = 'MAINTAINER') => {
    // expiredAt is optional
    findReadMetadataCheckbox().vm.$emit('input', true);
    findReadValueCheckbox().vm.$emit('input', true);
    findDeleteCheckbox().vm.$emit('input', true);

    findPrincipalField().vm.$emit('select', selectedItem);

    await nextTick();
  };

  const submitPermission = async ({
    includeOptionalFields = false,
    selectedItem = 'MAINTAINER',
  } = {}) => {
    if (includeOptionalFields) {
      findDatepicker().vm.$emit('input', new Date('2055-08-12'));
    }

    await inputRequiredFields(selectedItem);
    findModal().vm.$emit('primary', { preventDefault: jest.fn() });
    await waitForPromises();
  };

  const waitForDebounce = () => {
    jest.runOnlyPendingTimers();
    return waitForPromises();
  };

  beforeEach(() => {
    mockCreatePermission = jest.fn().mockResolvedValue(mockCreatePermissionResponse);
    mockMemberSearchQuery = jest.fn().mockResolvedValue(mockProjectMembersQueryResponse);
  });

  describe('template', () => {
    beforeEach(() => {
      createComponent();
    });

    describe('when permission category is not provided', () => {
      it('hides modal', () => {
        expect(findModal().props('visible')).toBe(false);
      });
    });
  });

  describe('modal behavior', () => {
    beforeEach(() => {
      createComponent({ permissionCategory: 'ROLE' });
    });

    it('selects Read secret details by default', () => {
      expect(findReadMetadataCheckbox().attributes('checked')).toBe('true');
    });

    it('enables all checkboxes by default', () => {
      expect(findReadValueCheckbox().attributes('disabled')).toBeUndefined();
      expect(findDeleteCheckbox().attributes('disabled')).toBeUndefined();
      expect(findCreateCheckbox().attributes('disabled')).toBeUndefined();
      expect(findUpdateCheckbox().attributes('disabled')).toBeUndefined();
    });

    it('renders a tooltip explaining that Read secret details is required', () => {
      const tooltip = getBinding(findTooltipIcon().element, 'gl-tooltip');

      expect(findTooltipIcon().exists()).toBe(true);
      expect(tooltip.value).toBeUndefined();
      expect(findTooltipIcon().attributes('title')).toBe('Required to select any other scope.');
    });

    it('makes the tooltip icon focusable so keyboard users can open the tooltip', () => {
      expect(findTooltipIcon().attributes('tabindex')).toBe('0');
    });

    describe('when the tooltip icon is clicked', () => {
      beforeEach(async () => {
        createComponent({ permissionCategory: 'ROLE', mountFn: mountExtended });
        await findTooltipIcon().trigger('click');
      });

      it('keeps Read secret details selected and the other scopes enabled', () => {
        expect(wrapper.find('input[type="checkbox"]').element.checked).toBe(true);
        expect(wrapper.findByTestId('create-checkbox').element.disabled).toBe(false);
      });
    });

    describe('when Read secret details is unselected', () => {
      beforeEach(async () => {
        findReadMetadataCheckbox().vm.$emit('input', false);
        await nextTick();
      });

      it('disables all other checkboxes', () => {
        expect(findReadValueCheckbox().attributes('disabled')).toBeDefined();
        expect(findDeleteCheckbox().attributes('disabled')).toBeDefined();
        expect(findCreateCheckbox().attributes('disabled')).toBeDefined();
        expect(findUpdateCheckbox().attributes('disabled')).toBeDefined();
      });

      describe('when the modal is hidden', () => {
        beforeEach(async () => {
          findModal().vm.$emit('hidden');
          await nextTick();
        });

        it('resets Read secret details to selected and the other scopes to enabled', () => {
          expect(findReadMetadataCheckbox().attributes('checked')).toBe('true');
          expect(findReadValueCheckbox().attributes('disabled')).toBeUndefined();
        });
      });
    });

    describe.each`
      modalEvent     | emittedEvent
      ${'canceled'}  | ${'hide'}
      ${'hidden'}    | ${'hide'}
      ${'secondary'} | ${'hide'}
    `('when $modalEvent event is triggered', ({ modalEvent, emittedEvent }) => {
      it(`emits the ${emittedEvent} event`, () => {
        expect(wrapper.emitted(emittedEvent)).toBeUndefined();

        findModal().vm.$emit(modalEvent);

        expect(wrapper.emitted(emittedEvent)).toHaveLength(1);
      });
    });
  });

  const USER_ITEMS = ['Administrator', 'John Doe', 'Olivia Owner'];
  const ROLE_ITEMS = ['Reporter', 'Security Manager', 'Developer', 'Maintainer'];

  describe.each([
    {
      contextName: 'project',
      contextConfig: contextConfigs[0],
    },
    {
      contextName: 'group',
      contextConfig: contextConfigs[1],
    },
  ])('$contextName context', ({ contextName, contextConfig }) => {
    describe.each`
      category  | title         | fieldItems    | selectedItem    | principalId
      ${'USER'} | ${'Add user'} | ${USER_ITEMS} | ${'john.doe'}   | ${2}
      ${'ROLE'} | ${'Add role'} | ${ROLE_ITEMS} | ${'MAINTAINER'} | ${40}
    `(
      '$category permissions form',
      ({ category, title, fieldItems, selectedItem, principalId }) => {
        beforeEach(async () => {
          mockCreatePermission = jest.fn().mockResolvedValue(contextConfig.mockSuccessResponse);
          mockMemberSearchQuery = jest
            .fn()
            .mockResolvedValue(contextConfig.mockMemberSearchQueryResponse);
          createComponent({ permissionCategory: category, context: contextName });
          if (category === 'USER') {
            findPrincipalField().vm.$emit('shown');
            await waitForPromises();
          }
        });

        it('renders modal', () => {
          expect(findModal().props('visible')).toBe(true);
        });

        it('renders template correctly', () => {
          expect(findModal().props('title')).toBe(title);
          expect(findDatepicker().exists()).toBe(true);
          expect(findReadMetadataCheckbox().text()).toContain('Read secret details');
          expect(findReadMetadataCheckbox().text()).toContain(
            'Read secret metadata. Does not grant permission to read secret values.',
          );
          expect(findReadValueCheckbox().text()).toContain('Read secret values');
          expect(findReadValueCheckbox().text()).toContain(
            'Retrieve secret values through the API.',
          );
          expect(findCreateCheckbox().text()).toMatch(/^Create secrets\s/);
          expect(findCreateCheckbox().find('p').text()).toBe(
            'Add new secrets. Does not grant permission to update existing secrets.',
          );
          expect(findUpdateCheckbox().text()).toMatch(/^Update secrets\s/);
          expect(findUpdateCheckbox().find('p').text()).toBe(
            'Update existing secrets. When cleared, users cannot update any secrets, including secrets they have created.',
          );
          expect(findDeleteCheckbox().text()).toContain('Delete secrets');
          expect(findDeleteCheckbox().text()).toContain('Permanently delete secrets.');
          expect(findScopesFormGroup().props('labelDescription')).toBe(
            'Select the access scopes to grant to this user for GitLab Secrets Manager and related API endpoints.',
          );
        });

        it('sets expiration date in the future', () => {
          const today = new Date();
          const expirationMinDate = findDatepicker().props('minDate').getTime();
          expect(expirationMinDate).toBeGreaterThan(today.getTime());
        });

        it('fills listbox with correct items', () => {
          const actualFieldItems = findPrincipalField()
            .props('items')
            .map((item) => item.text);

          expect(actualFieldItems).toEqual(fieldItems);
        });

        it('calls the create mutation with the correct variables', async () => {
          await submitPermission({ includeOptionalFields: true, selectedItem });

          expect(mockCreatePermission).toHaveBeenCalledWith({
            fullPath: contextConfig.fullPath,
            principal: {
              id: principalId,
              type: category,
            },
            actions: ['READ', 'READ_VALUE', 'DELETE'],
            expiredAt: '2055-08-12',
          });
        });

        describe('when only Create is selected', () => {
          beforeEach(async () => {
            findReadMetadataCheckbox().vm.$emit('input', true);
            findCreateCheckbox().vm.$emit('input', true);
            findPrincipalField().vm.$emit('select', selectedItem);
            await nextTick();

            findModal().vm.$emit('primary', { preventDefault: jest.fn() });
            await waitForPromises();
          });

          it('calls the create mutation with the CREATE action', () => {
            expect(mockCreatePermission).toHaveBeenCalledWith(
              expect.objectContaining({ actions: ['READ', 'CREATE'] }),
            );
          });
        });

        describe('when Create and Update are selected', () => {
          beforeEach(async () => {
            findReadMetadataCheckbox().vm.$emit('input', true);
            findCreateCheckbox().vm.$emit('input', true);
            await nextTick();
            findUpdateCheckbox().vm.$emit('input', true);
            findPrincipalField().vm.$emit('select', selectedItem);
            await nextTick();

            findModal().vm.$emit('primary', { preventDefault: jest.fn() });
            await waitForPromises();
          });

          it('calls the create mutation with the CREATE and UPDATE actions', () => {
            expect(mockCreatePermission).toHaveBeenCalledWith(
              expect.objectContaining({ actions: ['READ', 'CREATE', 'UPDATE'] }),
            );
          });
        });

        describe('when only Update is selected', () => {
          beforeEach(async () => {
            findReadMetadataCheckbox().vm.$emit('input', true);
            await nextTick();
            findUpdateCheckbox().vm.$emit('input', true);
            findPrincipalField().vm.$emit('select', selectedItem);
            await nextTick();

            findModal().vm.$emit('primary', { preventDefault: jest.fn() });
            await waitForPromises();
          });

          it('calls the create mutation with the UPDATE action', () => {
            expect(mockCreatePermission).toHaveBeenCalledWith(
              expect.objectContaining({ actions: ['READ', 'UPDATE'] }),
            );
          });
        });

        describe('when Create is cleared after Update is selected', () => {
          beforeEach(async () => {
            findReadMetadataCheckbox().vm.$emit('input', true);
            findCreateCheckbox().vm.$emit('input', true);
            findUpdateCheckbox().vm.$emit('input', true);
            await nextTick();
            findCreateCheckbox().vm.$emit('input', false);
            findPrincipalField().vm.$emit('select', selectedItem);
            await nextTick();

            findModal().vm.$emit('primary', { preventDefault: jest.fn() });
            await waitForPromises();
          });

          it('keeps Update selected', () => {
            expect(mockCreatePermission).toHaveBeenCalledWith(
              expect.objectContaining({ actions: ['READ', 'UPDATE'] }),
            );
          });
        });
      },
    );

    describe('when an Owner user is selected', () => {
      beforeEach(async () => {
        mockCreatePermission = jest.fn().mockResolvedValue(contextConfig.mockSuccessResponse);
        mockMemberSearchQuery = jest
          .fn()
          .mockResolvedValue(contextConfig.mockMemberSearchQueryResponse);
        createComponent({ permissionCategory: 'USER', context: contextName });
        findPrincipalField().vm.$emit('shown');
        await waitForPromises();
      });

      it('lists the Owner user in the listbox', () => {
        const items = findPrincipalField().props('items');

        expect(items.map((item) => item.value)).toContain('olivia.owner');
      });

      it('submits the Owner as a USER principal', async () => {
        await submitPermission({ selectedItem: 'olivia.owner' });

        expect(mockCreatePermission).toHaveBeenCalledWith(
          expect.objectContaining({ principal: { type: 'USER', id: 3 } }),
        );
      });
    });

    describe('when submission is successful', () => {
      beforeEach(() => {
        mockCreatePermission = jest.fn().mockResolvedValue(contextConfig.mockSuccessResponse);
        mockMemberSearchQuery = jest
          .fn()
          .mockResolvedValue(contextConfig.mockMemberSearchQueryResponse);
        createComponent({ permissionCategory: 'ROLE', context: contextName });
      });

      it('disables submission button by default', () => {
        expect(findModal().props('actionPrimary').attributes.disabled).toBe(true);
      });

      describe('when required fields are provided', () => {
        it('enables submission button', async () => {
          await inputRequiredFields();

          expect(findModal().props('actionPrimary').attributes.disabled).toBe(false);
        });
      });

      describe('when Read secret details is cleared but other scopes are selected', () => {
        beforeEach(async () => {
          await inputRequiredFields();
          findReadMetadataCheckbox().vm.$emit('input', false);
          await nextTick();
        });

        it('disables submission button', () => {
          expect(findModal().props('actionPrimary').attributes.disabled).toBe(true);
        });
      });

      it('emits the refetch event', async () => {
        expect(wrapper.emitted('refetch')).toBeUndefined();

        await submitPermission();

        expect(wrapper.emitted('refetch')).toHaveLength(1);
      });

      it('hides modal and shows toast message on successful submission', async () => {
        expect(mockCreatePermission).toHaveBeenCalledTimes(0);

        await submitPermission();

        expect(mockCreatePermission).toHaveBeenCalledTimes(1);
        expect(wrapper.emitted('hide')).toHaveLength(1);
        expect(mockToastShow).toHaveBeenCalledWith(
          'Secrets manager permissions were successfully updated.',
        );
      });
    });

    describe('when submission returns errors', () => {
      beforeEach(() => {
        mockCreatePermission = jest
          .fn()
          .mockResolvedValue(contextConfig.mockErrorResponse('This permission is invalid.'));
        mockMemberSearchQuery = jest
          .fn()
          .mockResolvedValue(contextConfig.mockMemberSearchQueryResponse);
        createComponent({ permissionCategory: 'ROLE', context: contextName });
      });

      it('renders error message from API', async () => {
        await submitPermission();

        expect(createAlert).toHaveBeenCalledWith({
          message: 'This permission is invalid.',
          containerSelector: ALERT_CONTAINER_SELECTOR,
        });
      });
    });

    describe('when submission fails', () => {
      const error = new Error('GraphQL error: API error');
      beforeEach(() => {
        mockCreatePermission = jest.fn().mockRejectedValue(error);
        mockMemberSearchQuery = jest
          .fn()
          .mockResolvedValue(contextConfig.mockMemberSearchQueryResponse);
        createComponent({ permissionCategory: 'ROLE', context: contextName });
      });

      it('renders error message with GraphQL prefix stripped', async () => {
        await submitPermission();

        expect(createAlert).toHaveBeenCalledWith({
          message: 'API error',
          captureError: true,
          error,
          containerSelector: ALERT_CONTAINER_SELECTOR,
        });
      });
    });

    describe('debounced search', () => {
      beforeEach(() => {
        mockCreatePermission = jest.fn().mockResolvedValue(contextConfig.mockSuccessResponse);
        mockMemberSearchQuery = jest
          .fn()
          .mockResolvedValue(contextConfig.mockMemberSearchQueryResponse);
        createComponent({ permissionCategory: 'USER', context: contextName });
      });

      it('uses debounced search for user listbox with correct relations from context_config', async () => {
        findPrincipalField().vm.$emit('shown');
        await waitForPromises();

        expect(mockMemberSearchQuery).toHaveBeenCalledTimes(1);
        expect(mockMemberSearchQuery).toHaveBeenCalledWith({
          fullPath: contextConfig.fullPath,
          search: '',
          accessLevels: ['REPORTER', 'DEVELOPER', 'MAINTAINER', 'OWNER'],
          relations: contextConfig.relations,
        });

        findPrincipalField().vm.$emit('search', 'Foo');
        await waitForDebounce();

        expect(mockMemberSearchQuery).toHaveBeenCalledTimes(2);
        expect(mockMemberSearchQuery).toHaveBeenCalledWith({
          fullPath: contextConfig.fullPath,
          search: 'Foo',
          accessLevels: ['REPORTER', 'DEVELOPER', 'MAINTAINER', 'OWNER'],
          relations: contextConfig.relations,
        });
      });
    });
  });
});
