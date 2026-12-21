import { nextTick } from 'vue';
import { GlFormInput, GlFormSelect } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SingleChoiceSelector from '~/vue_shared/components/single_choice_selector.vue';
import SharedProjectCreationFields from '~/projects/new_v2/components/shared_project_creation_fields.vue';
import NewProjectDestinationSelect from '~/projects/new_v2/components/project_destination_select.vue';
import ProjectNameValidator from '~/projects/new_v2/components/project_name_validator.vue';
import { DEPLOYMENT_TARGET_SELECTIONS } from '~/projects/new_v2/form_constants';

describe('Project creation form fields component', () => {
  let wrapper;

  const defaultProps = {
    namespace: {
      id: '1',
      fullPath: 'root',
      visibility: 'public',
    },
  };

  const createComponent = ({ props = {}, provide = {} } = {}) => {
    wrapper = shallowMountExtended(SharedProjectCreationFields, {
      propsData: {
        ...defaultProps,
        ...props,
      },
      provide: {
        ...provide,
      },
      stubs: {
        GlFormInput,
        GlFormSelect,
      },
    });
  };

  const findProjectNameInput = () => wrapper.findByTestId('project-name-input');
  const findProjectNameInputComponent = () => wrapper.findComponentByTestId('project-name-input');
  const findProjectSlugInput = () => wrapper.findByTestId('project-slug-input');
  const findNamespaceSelect = () => wrapper.findComponent(NewProjectDestinationSelect);
  const findDeploymentTargetSelect = () => wrapper.findComponent(GlFormSelect);
  const findKubernetesHelpLink = () => wrapper.findByTestId('kubernetes-help-link');
  const findVisibilitySelector = () => wrapper.findComponent(SingleChoiceSelector);
  const findProjectNameValidator = () => wrapper.findComponent(ProjectNameValidator);
  const findPrivateVisibilityLevelOption = () =>
    wrapper.findComponentByTestId('private-visibility-level');
  const findInternalVisibilityLevelOption = () =>
    wrapper.findComponentByTestId('internal-visibility-level');
  const findPublicVisibilityLevelOption = () =>
    wrapper.findComponentByTestId('public-visibility-level');

  describe('target select', () => {
    it('renders the optional deployment target select', () => {
      createComponent();

      expect(findDeploymentTargetSelect().exists()).toBe(true);
      expect(findKubernetesHelpLink().exists()).toBe(false);
    });

    it('has all the options', () => {
      createComponent();

      expect(findDeploymentTargetSelect().props('options')).toEqual(DEPLOYMENT_TARGET_SELECTIONS);
    });
  });

  it('initializes destination with the provided namespace prop', () => {
    createComponent();
    expect(findNamespaceSelect().props('namespaceId')).toBe(defaultProps.namespace.id);
    expect(findNamespaceSelect().props('namespaceFullPath')).toBe(defaultProps.namespace.fullPath);
  });

  it('updates project slug according to a project name', async () => {
    createComponent();

    // NOTE: vue3 test needs the .setValue(value) and the vm.$emit('input'),
    // while the vue2 needs either .setValue(value) or vm.$emit('input', value)
    const value = 'My Awesome Project 123';
    findProjectNameInput().setValue(value);
    findProjectNameInputComponent().vm.$emit('input', value);
    await nextTick();

    expect(findProjectSlugInput().element.value).toBe('my-awesome-project-123');
  });

  describe('when a project name is typed', () => {
    beforeEach(async () => {
      createComponent();
      findProjectNameInputComponent().vm.$emit('input', 'test');
      await nextTick();
    });

    it('keeps the project slug in sync with the project name as characters are deleted', async () => {
      expect(findProjectSlugInput().element.value).toBe('test');

      findProjectNameInputComponent().vm.$emit('input', 'tes');
      await nextTick();

      expect(findProjectSlugInput().element.value).toBe('tes');
    });
  });

  describe('when a new namespace is selected', () => {
    beforeEach(async () => {
      createComponent();
      findNamespaceSelect().vm.$emit('on-select-namespace', {
        id: '2',
        fullPath: 'group/subgroup',
        visibility: 'public',
      });
      await nextTick();
    });

    it('updates ProjectNameValidator namespace', () => {
      expect(findProjectNameValidator().props('namespaceFullPath')).toBe('group/subgroup');
    });
  });

  describe('validation', () => {
    describe('when project name is cleared', () => {
      let formGroup;

      beforeEach(async () => {
        createComponent();
        findProjectNameInput().setValue('');
        findProjectNameInput().trigger('blur');
        await nextTick();
        formGroup = wrapper.findComponentByTestId('project-name-group');
      });

      it('shows an error message', () => {
        expect(formGroup.props('invalidFeedback')).toBe('Please enter project name.');
      });
    });

    describe('when slug is cleared', () => {
      let formGroup;

      beforeEach(async () => {
        createComponent();
        findProjectSlugInput().setValue('');
        findProjectSlugInput().trigger('blur');
        await nextTick();
        formGroup = wrapper.findComponentByTestId('project-slug-group');
      });

      it('shows an error message', () => {
        expect(formGroup.props('invalidFeedback')).toBe('Please enter project slug.');
      });
    });

    it('renders a project name availability alert', async () => {
      createComponent();

      findProjectNameInput().setValue('Test Name');
      findProjectNameInput().trigger('blur');
      findProjectSlugInput().setValue('test-name');
      findProjectSlugInput().trigger('blur');

      await nextTick();

      expect(findProjectNameValidator().exists()).toBe(true);
      expect(findProjectNameValidator().props()).toEqual({
        namespaceFullPath: 'root',
        projectPath: 'test-name',
        projectName: 'Test Name',
      });
    });

    describe('when project name validation status changes', () => {
      beforeEach(() => {
        createComponent();
        findProjectNameInput().setValue('Test Name');
        findProjectNameInput().trigger('blur');
        findProjectSlugInput().setValue('test-name');
        findProjectSlugInput().trigger('blur');
        findProjectNameValidator().vm.$emit('on-validation', true);
      });

      it('emits on-validate-project-fields', () => {
        expect(wrapper.emitted('on-validate-project-fields')[0][0]).toEqual(true);
      });
    });

    describe('when project name validation fails', () => {
      beforeEach(() => {
        createComponent();
        findProjectNameValidator().vm.$emit('on-validation', false);
      });

      it('emits on-validate-project-fields with false', () => {
        expect(wrapper.emitted('on-validate-project-fields')[0][0]).toEqual(false);
      });
    });

    describe('when the project name validator is loading', () => {
      beforeEach(() => {
        createComponent();
        findProjectNameValidator().vm.$emit('on-loading', true);
      });

      it('emits on-project-fields-loading', () => {
        expect(wrapper.emitted('on-project-fields-loading')).toEqual([[true]]);
      });
    });
  });

  describe('visibility selector', () => {
    describe('when there are no restrictions and parent is public', () => {
      beforeEach(async () => {
        createComponent();
        await nextTick();
      });

      it('renders all levels', () => {
        expect(findPrivateVisibilityLevelOption().props('disabled')).toBe(false);
        expect(findPrivateVisibilityLevelOption().props('description')).toBe(
          'Project access must be granted explicitly to each user. If this project is part of a group, access is granted to members of the group.',
        );
        expect(findInternalVisibilityLevelOption().props('disabled')).toBe(false);
        expect(findInternalVisibilityLevelOption().props('description')).toBe(
          'The project can be accessed by any logged in user except external users.',
        );
        expect(findPublicVisibilityLevelOption().props('disabled')).toBe(false);
        expect(findPublicVisibilityLevelOption().props('description')).toBe(
          'The project can be accessed without any authentication.',
        );
      });

      it('recalculates visibility options after the namespace changes', async () => {
        expect(findPrivateVisibilityLevelOption().props('disabled')).toBe(false);
        expect(findInternalVisibilityLevelOption().props('disabled')).toBe(false);
        expect(findPublicVisibilityLevelOption().props('disabled')).toBe(false);

        findNamespaceSelect().vm.$emit('on-select-namespace', {
          id: '2',
          fullPath: 'private-group',
          visibility: 'private',
        });
        await nextTick();

        expect(findPrivateVisibilityLevelOption().props('disabled')).toBe(false);
        // cannot change to higher visibility than private
        expect(findInternalVisibilityLevelOption().props('disabled')).toBe(true);
        expect(findPublicVisibilityLevelOption().props('disabled')).toBe(true);
      });
    });

    describe('when an admin restricts the internal visibility level', () => {
      beforeEach(async () => {
        createComponent({
          provide: { restrictedVisibilityLevels: [10] },
        });
        await nextTick();
      });

      it('renders internal visibility level as disabled', () => {
        expect(findPrivateVisibilityLevelOption().props('disabled')).toBe(false);
        expect(findInternalVisibilityLevelOption().props('disabled')).toBe(true);
        expect(findPublicVisibilityLevelOption().props('disabled')).toBe(false);
      });
    });

    describe('when parent is private', () => {
      beforeEach(async () => {
        createComponent({
          props: {
            namespace: {
              id: '1',
              fullPath: 'root',
              visibility: 'private',
            },
          },
        });
        await nextTick();
      });

      it('renders public and internal visibility levels as disabled', () => {
        expect(findPrivateVisibilityLevelOption().props('disabled')).toBe(false);
        expect(findInternalVisibilityLevelOption().props('disabled')).toBe(true);
        expect(findPublicVisibilityLevelOption().props('disabled')).toBe(true);
      });
    });

    describe('when an admin sets internal as the default visibility', () => {
      beforeEach(() => {
        createComponent({
          provide: { defaultProjectVisibility: '10' },
        });
      });

      it('renders internal visibility level as default', () => {
        expect(findVisibilitySelector().props('checked')).toBe('10');
      });
    });
  });
});
