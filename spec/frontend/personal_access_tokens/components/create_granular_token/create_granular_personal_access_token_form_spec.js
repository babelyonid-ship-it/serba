import {
  GlForm,
  GlFormGroup,
  GlFormInput,
  GlFormTextarea,
  GlButton,
  GlLink,
  GlSprintf,
  GlLoadingIcon,
  GlFormCheckbox,
} from '@gitlab/ui';
import { cloneDeep } from 'lodash-es';
import timezoneMock from 'timezone-mock';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import setWindowLocation from 'helpers/set_window_location_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import { createAlert } from '~/alert';
import { helpPagePath } from '~/helpers/help_page_helper';
import { scrollTo, scrollToElement } from '~/lib/utils/scroll_utils';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import CreateGranularPersonalAccessTokenForm from '~/personal_access_tokens/components/create_granular_token/create_granular_personal_access_token_form.vue';
import PersonalAccessTokenExpirationDate from '~/personal_access_tokens/components/create_granular_token/personal_access_token_expiration_date.vue';
import PersonalAccessTokenScopeSelector from '~/personal_access_tokens/components/create_granular_token/personal_access_token_scope_selector.vue';
import PersonalAccessTokenNamespaceSelector from '~/personal_access_tokens/components/create_granular_token/personal_access_token_namespace_selector.vue';
import GranularPermissionsSelector from '~/vue_shared/access_tokens/components/granular_permissions_selector.vue';
import ConfirmUnsavedChangesDialog from '~/vue_shared/components/confirm_unsaved_changes_dialog.vue';
import CreatedPersonalAccessToken from '~/personal_access_tokens/components/created_personal_access_token.vue';
import createGranularPersonalAccessTokenMutation from '~/personal_access_tokens/graphql/create_granular_personal_access_token.mutation.graphql';
import getSourcePersonalAccessToken from '~/personal_access_tokens/graphql/get_source_personal_access_token.query.graphql';
import { MAX_NAME_LENGTH, MAX_DESCRIPTION_LENGTH } from '~/personal_access_tokens/constants';
import {
  mockCreateMutationResponse,
  mockCreateMutationInput,
  mockSourceTokenQueryResponse,
  mockGroupScopedTokenQueryResponse,
  mockProjectScopedTokenQueryResponse,
  mockUserScopedTokenQueryResponse,
  mockNullDescriptionTokenQueryResponse,
  mockLegacySourceTokenQueryResponse,
} from '../../mock_data';
import { mockGroups, mockProjects } from '../../../vue_shared/access_tokens/mock_data';

const { bindInternalEventDocument } = useMockInternalEventsTracking();

jest.mock('~/alert');
jest.mock('~/lib/utils/scroll_utils');

Vue.use(VueApollo);

describe('CreateGranularPersonalAccessTokenForm', () => {
  let wrapper;
  let mockApollo;

  const mockMutationHandler = jest.fn().mockResolvedValue(mockCreateMutationResponse);
  const mockSourceTokenHandler = jest.fn().mockResolvedValue(mockGroupScopedTokenQueryResponse);

  const createComponent = ({
    mutationHandler = mockMutationHandler,
    sourceTokenHandler = mockSourceTokenHandler,
    provide = {},
  } = {}) => {
    mockApollo = createMockApollo([
      [createGranularPersonalAccessTokenMutation, mutationHandler],
      [getSourcePersonalAccessToken, sourceTokenHandler],
    ]);

    wrapper = shallowMountExtended(CreateGranularPersonalAccessTokenForm, {
      apolloProvider: mockApollo,
      provide: {
        accessTokenMaxDate: '2025-12-31',
        accessTokenTableUrl: '/-/personal_access_tokens',
        ...provide,
      },
      stubs: {
        GlSprintf,
        AskDapPermissions: true,
      },
    });
  };

  const findForm = () => wrapper.findComponent(GlForm);
  const findPageHeading = () => wrapper.findComponent(PageHeading);

  const findNameFormGroup = () => wrapper.findAllComponents(GlFormGroup).at(0);
  const findDescriptionFormGroup = () => wrapper.findAllComponents(GlFormGroup).at(1);
  const findNameInput = () => wrapper.findComponent(GlFormInput);
  const findDescriptionTextarea = () => wrapper.findComponent(GlFormTextarea);
  const findExpirationDateComponent = () =>
    wrapper.findComponent(PersonalAccessTokenExpirationDate);

  const findScopeSelectorComponent = () => wrapper.findComponent(PersonalAccessTokenScopeSelector);
  const findNamespaceSelector = () => wrapper.findComponent(PersonalAccessTokenNamespaceSelector);

  const findLink = () => wrapper.findComponent(GlLink);
  const findLinks = () => wrapper.findAllComponents(GlLink);

  const findPermissionsSelector = () => wrapper.findComponent(GranularPermissionsSelector);
  const emitPermissions = ({ groupPermissions, userPermissions, instancePermissions } = {}) =>
    findPermissionsSelector().vm.$emit('input', {
      namespace: groupPermissions ? mockCreateMutationInput.group.permissions : [],
      user: userPermissions ? mockCreateMutationInput.user.permissions : [],
      instance: instancePermissions ? mockCreateMutationInput.instance.permissions : [],
    });

  const findCreateButton = () => wrapper.findAllComponents(GlButton).at(0);
  const findCancelButton = () => wrapper.findAllComponents(GlButton).at(1);

  const findConfirmDialog = () => wrapper.findComponent(ConfirmUnsavedChangesDialog);
  const findCreatedToken = () => wrapper.findComponent(CreatedPersonalAccessToken);
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findSudoCheckbox = () => wrapper.findComponent(GlFormCheckbox);

  const fillFormWithValidData = async (
    options = { groupPermissions: true, userPermissions: true, instancePermissions: false },
  ) => {
    findNameInput().vm.$emit('input', mockCreateMutationInput.name);
    findDescriptionTextarea().vm.$emit('input', mockCreateMutationInput.description);
    findExpirationDateComponent().vm.$emit('input', mockCreateMutationInput.expirationDate);

    if (options.groupPermissions) {
      findScopeSelectorComponent().vm.$emit('input', mockCreateMutationInput.group.access);

      await nextTick();

      findNamespaceSelector().vm.$emit('input', [mockProjects[0], mockGroups[0]]);
    }

    emitPermissions(options);
  };

  const fillAndSubmitForm = async (options) => {
    await fillFormWithValidData(options);
    findCreateButton().vm.$emit('click');
    return waitForPromises();
  };

  beforeEach(() => {
    createComponent();
  });

  it('renders the page heading', () => {
    expect(findPageHeading().exists()).toBe(true);
    expect(findPageHeading().text()).toContain('Generate fine-grained token');
    expect(findPageHeading().text()).toContain(
      'Fine-grained personal access tokens give you granular control over the specific resources and actions available to the token.',
    );
  });

  describe('sudo checkbox', () => {
    describe('when sudo is not available', () => {
      beforeEach(() => {
        createComponent();
      });

      it('is hidden', () => {
        expect(findSudoCheckbox().exists()).toBe(false);
      });
    });

    describe('when sudo is available', () => {
      beforeEach(() => {
        createComponent({ provide: { canEnableSudo: true } });
      });

      it('is shown', () => {
        expect(findSudoCheckbox().exists()).toBe(true);
      });
    });

    describe('when the checkbox is checked', () => {
      beforeEach(async () => {
        createComponent({ provide: { canEnableSudo: true } });
        findSudoCheckbox().vm.$emit('input', true);
        await fillAndSubmitForm();
      });

      it('submits the form with sudo enabled', () => {
        expect(mockMutationHandler).toHaveBeenCalledWith({
          input: expect.objectContaining({ sudo: true }),
        });
      });
    });
  });

  describe('form fields', () => {
    it('renders the form container', () => {
      expect(findForm().exists()).toBe(true);
      expect(findForm().classes()).toContain('js-quick-submit');

      expect(findCreatedToken().exists()).toBe(false);
    });

    it('renders the name field with correct label', () => {
      expect(findNameFormGroup().exists()).toBe(true);
      expect(findNameFormGroup().attributes('label')).toBe('Name');
      expect(findNameFormGroup().props('labelFor')).toBe('token-name');

      expect(findNameInput().exists()).toBe(true);
      expect(findNameInput().attributes()).toMatchObject({
        id: 'token-name',
        maxlength: `${MAX_NAME_LENGTH}`,
      });
    });

    it('renders the description field with correct label', () => {
      expect(findDescriptionFormGroup().exists()).toBe(true);
      expect(findDescriptionFormGroup().attributes('label')).toBe('Description');
      expect(findDescriptionFormGroup().props('labelFor')).toBe('token-description');

      expect(findDescriptionTextarea().exists()).toBe(true);
      expect(findDescriptionTextarea().attributes()).toMatchObject({
        id: 'token-description',
        maxlength: `${MAX_DESCRIPTION_LENGTH}`,
      });
    });

    it('renders the expiration date component', () => {
      expect(findExpirationDateComponent().exists()).toBe(true);
    });

    it('renders the scope selector component', () => {
      expect(findScopeSelectorComponent().exists()).toBe(true);
    });

    describe('when access is `SELECTED_MEMBERSHIPS`', () => {
      it('renders namespace selector', async () => {
        expect(findNamespaceSelector().exists()).toBe(false);

        await findScopeSelectorComponent().vm.$emit('input', 'SELECTED_MEMBERSHIPS');

        expect(findNamespaceSelector().exists()).toBe(true);
      });
    });

    it('displays the add permissions heading and description', () => {
      const text = wrapper.text().replace(/\s+/g, ' ');
      expect(text).toContain('Add resource permissions');
      expect(text).toContain(
        'Add only the minimum resource and permissions needed for your token. Permissions not included in your assigned role have no effect.',
      );

      expect(findLink().attributes('href')).toBe(
        helpPagePath('auth/tokens/fine_grained_access_tokens.md'),
      );
    });

    it('opens the documentation link in a new tab', () => {
      expect(findLink().attributes('target')).toBe('_blank');
    });

    it('displays the public access note with a link to the publicly accessible endpoints docs', () => {
      const text = wrapper.text().replace(/\s+/g, ' ');
      expect(text).toContain(
        'Publicly visible resources are accessible without a permission. See the list of publicly accessible endpoints',
      );

      const publicAccessLink = findLinks().at(1);
      expect(publicAccessLink.attributes('href')).toBe(
        helpPagePath('auth/tokens/fine_grained_access_tokens_rest.md', {
          anchor: 'publicly-accessible-endpoints',
        }),
      );
      expect(publicAccessLink.attributes('target')).toBe('_blank');
    });

    it('renders the permissions selector with the form permissions', () => {
      expect(findPermissionsSelector().exists()).toBe(true);
      expect(findPermissionsSelector().props('value')).toEqual({
        namespace: [],
        user: [],
        instance: [],
      });
    });
  });

  describe('form buttons', () => {
    it('renders the cancel button', () => {
      expect(findCancelButton().exists()).toBe(true);
      expect(findCancelButton().text()).toBe('Cancel');
      expect(findCancelButton().attributes('href')).toBe('/-/personal_access_tokens');
    });

    it('renders the create button', () => {
      expect(findCreateButton().exists()).toBe(true);
      expect(findCreateButton().props('variant')).toBe('confirm');
      expect(findCreateButton().text()).toBe('Generate token');
    });
  });

  describe('form validation', () => {
    it('validates name is required', async () => {
      await findCreateButton().vm.$emit('click');

      expect(findNameFormGroup().props('invalidFeedback')).toBe('Add token name.');
    });

    it('validates description is required', async () => {
      await findCreateButton().vm.$emit('click');

      expect(findDescriptionFormGroup().props('invalidFeedback')).toBe('Add token description.');
    });

    describe('when `accessTokenMaxDate` is null', () => {
      beforeEach(async () => {
        createComponent({ provide: { accessTokenMaxDate: null } });
        await findCreateButton().vm.$emit('click');
      });

      it('does not validate expiration date', () => {
        expect(findExpirationDateComponent().props('error')).toBe('');
      });
    });

    describe('when group permissions are selected', () => {
      beforeEach(async () => {
        emitPermissions({ groupPermissions: true });
        await findCreateButton().vm.$emit('click');
      });

      it('validates scope is required', () => {
        expect(findScopeSelectorComponent().props('error')).toBe('Set group and project access.');
      });
    });

    it('validates namespaces are required if access `SELECTED_MEMBERSHIPS`', async () => {
      findScopeSelectorComponent().vm.$emit('input', 'SELECTED_MEMBERSHIPS');
      await findCreateButton().vm.$emit('click');

      expect(findNamespaceSelector().props('error')).toBe(
        'At least one group or project is required.',
      );
    });

    it('validates permissions are required', async () => {
      await findCreateButton().vm.$emit('click');

      expect(findPermissionsSelector().props('error')).toBe(
        'Add at least one resource with permissions.',
      );
    });
  });

  describe('unsaved changes dialog', () => {
    it('renders the confirm unsaved changes dialog', () => {
      expect(findConfirmDialog().exists()).toBe(true);
    });

    describe('when form is pristine', () => {
      it('passes hasUnsavedChanges as false', () => {
        expect(findConfirmDialog().props('hasUnsavedChanges')).toBe(false);
      });
    });

    describe.each`
      field               | action
      ${'name'}           | ${() => findNameInput().vm.$emit('input', 'test')}
      ${'description'}    | ${() => findDescriptionTextarea().vm.$emit('input', 'test')}
      ${'expirationDate'} | ${() => findExpirationDateComponent().vm.$emit('input', new Date())}
      ${'access'}         | ${() => findScopeSelectorComponent().vm.$emit('input', 'ALL_MEMBERSHIPS')}
    `('when $field is changed', ({ action }) => {
      beforeEach(async () => {
        action();
        await nextTick();
      });

      it('passes hasUnsavedChanges as true', () => {
        expect(findConfirmDialog().props('hasUnsavedChanges')).toBe(true);
      });
    });

    describe('when permissions are changed', () => {
      beforeEach(async () => {
        findPermissionsSelector().vm.$emit('input', {
          namespace: ['read_project'],
          user: [],
          instance: [],
        });
        await nextTick();
      });

      it('passes hasUnsavedChanges as true', () => {
        expect(findConfirmDialog().props('hasUnsavedChanges')).toBe(true);
      });
    });
  });

  describe('form submission', () => {
    describe('when form is invalid', () => {
      beforeEach(async () => {
        await fillFormWithValidData();
        findNameInput().vm.$emit('input', '');
        await findCreateButton().vm.$emit('click');
      });

      it('does not submit', () => {
        expect(mockMutationHandler).not.toHaveBeenCalled();
      });
    });

    describe('when validation fails', () => {
      beforeEach(async () => {
        findNameFormGroup().element.classList.add('invalid-feedback');
        await findCreateButton().vm.$emit('click');
        await nextTick();
      });

      it('scrolls to the first invalid field', () => {
        expect(scrollToElement).toHaveBeenCalledWith(findNameFormGroup().element, {
          behavior: 'smooth',
          offset: -100,
        });
      });
    });

    describe('when both group & user permissions are selected', () => {
      beforeEach(async () => {
        await fillFormWithValidData();
        await findCreateButton().vm.$emit('click');
      });

      it('submits form with correct variables', () => {
        expect(mockMutationHandler).toHaveBeenCalledWith({
          input: {
            name: mockCreateMutationInput.name,
            description: mockCreateMutationInput.description,
            expiresAt: '2025-12-31',
            sudo: false,
            granularScopes: [
              {
                access: mockCreateMutationInput.group.access,
                resourceIds: mockCreateMutationInput.group.resourceIds,
                permissions: mockCreateMutationInput.group.permissions,
              },
              {
                access: mockCreateMutationInput.user.access,
                permissions: mockCreateMutationInput.user.permissions,
              },
            ],
          },
        });
      });
    });

    describe('when only user permissions are selected', () => {
      beforeEach(async () => {
        await fillAndSubmitForm({ groupPermissions: false, userPermissions: true });
      });

      it('submits form with correct variables', () => {
        expect(mockMutationHandler).toHaveBeenCalledWith({
          input: {
            name: mockCreateMutationInput.name,
            description: mockCreateMutationInput.description,
            expiresAt: '2025-12-31',
            sudo: false,
            granularScopes: [
              {
                access: mockCreateMutationInput.user.access,
                permissions: mockCreateMutationInput.user.permissions,
              },
            ],
          },
        });
      });
    });

    describe('when only group permissions are selected', () => {
      beforeEach(async () => {
        await fillAndSubmitForm({ groupPermissions: true, userPermissions: false });
      });

      it('submits form with correct variables', () => {
        expect(mockMutationHandler).toHaveBeenCalledWith({
          input: {
            name: mockCreateMutationInput.name,
            description: mockCreateMutationInput.description,
            expiresAt: '2025-12-31',
            sudo: false,
            granularScopes: [
              {
                access: mockCreateMutationInput.group.access,
                resourceIds: mockCreateMutationInput.group.resourceIds,
                permissions: mockCreateMutationInput.group.permissions,
              },
            ],
          },
        });
      });
    });

    describe('when instance permissions are selected', () => {
      beforeEach(async () => {
        await fillAndSubmitForm({
          groupPermissions: false,
          userPermissions: false,
          instancePermissions: true,
        });
      });

      it('submits form with an instance scope', () => {
        expect(mockMutationHandler).toHaveBeenCalledWith({
          input: {
            name: mockCreateMutationInput.name,
            description: mockCreateMutationInput.description,
            expiresAt: '2025-12-31',
            sudo: false,
            granularScopes: [
              {
                access: mockCreateMutationInput.instance.access,
                permissions: mockCreateMutationInput.instance.permissions,
              },
            ],
          },
        });
      });
    });

    describe('when the expiration date is cleared', () => {
      beforeEach(async () => {
        createComponent({ provide: { accessTokenMaxDate: null } });

        await fillFormWithValidData();
        findExpirationDateComponent().vm.$emit('input', null);
        await findCreateButton().vm.$emit('click');
      });

      it('submits a null expiration date', () => {
        expect(mockMutationHandler).toHaveBeenCalledWith({
          input: expect.objectContaining({ expiresAt: null }),
        });
      });
    });

    describe.each(['US/Pacific', 'UTC', 'Australia/Adelaide'])(
      'when the browser time zone is %s',
      (timezone) => {
        beforeEach(async () => {
          timezoneMock.register(timezone);

          await fillFormWithValidData();
          findExpirationDateComponent().vm.$emit('input', new Date(2026, 0, 15));
          await findCreateButton().vm.$emit('click');
        });

        afterEach(() => {
          timezoneMock.unregister();
        });

        it('submits the picked calendar date', () => {
          expect(mockMutationHandler).toHaveBeenCalledWith({
            input: expect.objectContaining({ expiresAt: '2026-01-15' }),
          });
        });
      },
    );

    it('displays the created token and hides the form', async () => {
      await fillAndSubmitForm();

      expect(findCreatedToken().props()).toMatchObject({
        token: 'xx',
        href: '/-/personal_access_tokens',
      });

      expect(findForm().exists()).toBe(false);
    });

    describe('after successful submission', () => {
      let trackEventSpy;

      beforeEach(async () => {
        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));

        await fillAndSubmitForm();
      });

      it('tracks form completion', () => {
        expect(trackEventSpy).toHaveBeenCalledWith(
          'complete_fine_grained_personal_access_token_form',
          {},
          undefined,
        );
      });
    });

    it('resets isFormDirty after successful submission', async () => {
      await fillFormWithValidData();
      await nextTick();

      expect(findConfirmDialog().props('hasUnsavedChanges')).toBe(true);

      await findCreateButton().vm.$emit('click');
      await waitForPromises();

      expect(findConfirmDialog().props('hasUnsavedChanges')).toBe(false);
    });

    describe('when mutation returns an error', () => {
      beforeEach(async () => {
        const errorMutationHandler = jest.fn().mockResolvedValue({
          data: {
            personalAccessTokenCreate: {
              token: null,
              errors: ['Error 1'],
            },
          },
        });
        createComponent({ mutationHandler: errorMutationHandler });
        await fillAndSubmitForm();
      });

      it('displays an error message', () => {
        expect(createAlert).toHaveBeenCalledWith({
          message: 'Error 1',
          captureError: true,
          error: expect.any(Error),
        });
      });
    });

    describe('when mutation call fails', () => {
      let error;

      beforeEach(async () => {
        error = new Error('Mutation call failed');
        createComponent({ mutationHandler: jest.fn().mockRejectedValue(error) });
        await fillAndSubmitForm();
      });

      it('displays an error message', () => {
        expect(createAlert).toHaveBeenCalledWith({
          message: 'Token generation unsuccessful. Please try again.',
          captureError: true,
          error,
        });

        expect(scrollTo).toHaveBeenCalledWith({ top: 0, behavior: 'smooth' }, wrapper.element);
      });
    });
  });

  describe('form abandonment tracking', () => {
    const dispatchBeforeUnload = () => window.dispatchEvent(new Event('beforeunload'));

    let trackEventSpy;

    describe('when the user attempts to leave the page', () => {
      beforeEach(() => {
        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));

        dispatchBeforeUnload();
      });

      it('tracks form abandonment', () => {
        expect(trackEventSpy).toHaveBeenCalledWith(
          'abandon_fine_grained_personal_access_token_form',
          {},
          undefined,
        );
      });
    });

    describe('when the user attempts to leave the page after a token is successfully created', () => {
      beforeEach(async () => {
        await fillAndSubmitForm();

        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));

        dispatchBeforeUnload();
      });

      it('does not track form abandonment', () => {
        expect(trackEventSpy).not.toHaveBeenCalledWith(
          'abandon_fine_grained_personal_access_token_form',
          {},
          undefined,
        );
      });
    });
  });

  describe('duplicating a token', () => {
    beforeEach(() => {
      window.gon = { current_user_id: 42 };
      setWindowLocation('?source_token_id=1');
    });

    it('shows a loading spinner while the source token query is in progress', () => {
      createComponent();

      expect(findLoadingIcon().exists()).toBe(true);
      expect(findForm().exists()).toBe(false);
    });

    it('hides the loading spinner and shows the form after the query completes', async () => {
      createComponent();
      await waitForPromises();

      expect(findLoadingIcon().exists()).toBe(false);
      expect(findForm().exists()).toBe(true);
    });

    it('fetches the source token with the correct variables', async () => {
      createComponent();
      await waitForPromises();

      expect(mockSourceTokenHandler).toHaveBeenCalledWith({
        userId: 'gid://gitlab/User/42',
        id: 'gid://gitlab/PersonalAccessToken/1',
      });
    });

    it('pre-populates name, description, and access from the fetched token', async () => {
      createComponent();
      await waitForPromises();

      expect(findNameInput().attributes('value')).toBe('Token 1 (copy)');
      expect(findDescriptionTextarea().attributes('value')).toBe('Test token 1');
      expect(findScopeSelectorComponent().props('value')).toBe('SELECTED_MEMBERSHIPS');
    });

    it('passes prefill permissions to the correct permission selectors by boundary', async () => {
      createComponent();
      await waitForPromises();

      expect(findPermissionsSelector().props('value').namespace).toEqual([
        'read_project',
        'write_project',
        'read_repository',
        'read_contributed_project',
      ]);

      expect(findPermissionsSelector().props('value').user).toEqual([]);
    });

    it('pre-populates namespace selector from the fetched token scopes', async () => {
      createComponent();
      await waitForPromises();

      expect(findNamespaceSelector().exists()).toBe(true);

      expect(findNamespaceSelector().props('value')).toEqual([
        expect.objectContaining({
          id: 'gid://gitlab/Group/1',
          fullPath: 'my-group',
          projectsCount: 5,
          descendantGroupsCount: 2,
        }),
      ]);
    });

    describe('when pre-populating project scopes', () => {
      beforeEach(async () => {
        createComponent({
          sourceTokenHandler: jest.fn().mockResolvedValue(mockProjectScopedTokenQueryResponse),
        });
        await waitForPromises();
      });

      it('uses the project object (not namespace)', () => {
        expect(findNamespaceSelector().props('value')).toEqual([
          expect.objectContaining({
            id: 'gid://gitlab/Project/10',
            fullPath: 'my-group/my-project',
            __typename: 'Project',
          }),
        ]);
      });
    });

    it('handles user-scope-only source token without setting access or namespaces', async () => {
      createComponent({
        sourceTokenHandler: jest.fn().mockResolvedValue(mockUserScopedTokenQueryResponse),
      });
      await waitForPromises();

      expect(findNameInput().attributes('value')).toBe('User Only Token (copy)');
      expect(findDescriptionTextarea().attributes('value')).toBe('A user-scoped token');
      expect(findNamespaceSelector().exists()).toBe(false);
      expect(findPermissionsSelector().props('value').namespace).toEqual([]);
      expect(findPermissionsSelector().props('value').user).toEqual([
        'read_user',
        'read_contributed_project',
      ]);
    });

    describe('when source token has null description', () => {
      beforeEach(async () => {
        createComponent({
          sourceTokenHandler: jest.fn().mockResolvedValue(mockNullDescriptionTokenQueryResponse),
        });
        await waitForPromises();
      });

      it('sets description to empty string', () => {
        expect(findDescriptionTextarea().attributes('value')).toBe('');
      });
    });

    describe('when source token is not granular', () => {
      beforeEach(async () => {
        createComponent({
          sourceTokenHandler: jest.fn().mockResolvedValue(mockLegacySourceTokenQueryResponse),
        });
        await waitForPromises();
      });

      it('does not pre-populate the form', () => {
        expect(findNameInput().attributes('value')).toBe('');
        expect(findDescriptionTextarea().attributes('value')).toBe('');
        expect(findScopeSelectorComponent().props('value')).toBeNull();
      });
    });

    describe('when the source token fetch fails', () => {
      let error;

      beforeEach(async () => {
        error = new Error('GraphQL error');
        createComponent({ sourceTokenHandler: jest.fn().mockRejectedValue(error) });
        await waitForPromises();
      });

      it('shows an alert', () => {
        expect(createAlert).toHaveBeenCalledWith(
          expect.objectContaining({
            message: 'Failed to load source token. Please fill in the form manually.',
            captureError: true,
            error,
          }),
        );
      });
    });

    describe('when source_token_id is absent', () => {
      let sourceTokenHandler;

      beforeEach(async () => {
        setWindowLocation('?');
        sourceTokenHandler = jest.fn().mockResolvedValue(mockSourceTokenQueryResponse);
        createComponent({ sourceTokenHandler });
        await waitForPromises();
      });

      it('does not fetch source token', () => {
        expect(sourceTokenHandler).not.toHaveBeenCalled();
      });
    });

    it('splits permissions correctly for tokens with both namespace and user scopes', async () => {
      createComponent({
        sourceTokenHandler: jest.fn().mockResolvedValue(mockSourceTokenQueryResponse),
      });

      await waitForPromises();

      expect(findPermissionsSelector().props('value').namespace).toEqual(['read_project']);

      expect(findPermissionsSelector().props('value').user).toEqual([
        'read_user',
        'read_contributed_project',
      ]);

      expect(findNamespaceSelector().props('value')).toEqual([
        expect.objectContaining({ id: 'gid://gitlab/Project/10' }),
      ]);
    });

    describe('sudo capability', () => {
      const sudoSourceTokenHandler = () => {
        const response = cloneDeep(mockGroupScopedTokenQueryResponse);
        response.data.user.personalAccessTokens.nodes[0].sudo = true;
        return jest.fn().mockResolvedValue(response);
      };

      describe('when an admin duplicates a sudo-enabled token', () => {
        beforeEach(async () => {
          createComponent({
            provide: { canEnableSudo: true },
            sourceTokenHandler: sudoSourceTokenHandler(),
          });
          await waitForPromises();
          findCreateButton().vm.$emit('click');
          await waitForPromises();
        });

        it('retains sudo', () => {
          expect(mockMutationHandler).toHaveBeenCalledWith({
            input: expect.objectContaining({ sudo: true }),
          });
        });
      });

      describe('when the user cannot use sudo', () => {
        beforeEach(async () => {
          createComponent({ sourceTokenHandler: sudoSourceTokenHandler() });
          await waitForPromises();
          findCreateButton().vm.$emit('click');
          await waitForPromises();
        });

        it('does not retain sudo', () => {
          expect(mockMutationHandler).toHaveBeenCalledWith({
            input: expect.objectContaining({ sudo: false }),
          });
        });
      });
    });
  });
});
