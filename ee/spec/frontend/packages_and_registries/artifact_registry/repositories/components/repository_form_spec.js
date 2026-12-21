import { GlFormRadio, GlIcon } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import ErrorsAlert from '~/vue_shared/components/errors_alert.vue';
import FormatLogo from 'ee/packages_and_registries/artifact_registry/repositories/components/format_logo.vue';
import RemoteSourceSection from 'ee/packages_and_registries/artifact_registry/repositories/components/remote_source_section.vue';
import RepositoryForm from 'ee/packages_and_registries/artifact_registry/repositories/components/repository_form.vue';
import SigningKeySection from 'ee/packages_and_registries/artifact_registry/repositories/components/signing_key_section.vue';
import UpstreamRepositoriesSection from 'ee/packages_and_registries/artifact_registry/repositories/components/upstream_repositories_section.vue';
import getUpstreamRepositoryCandidatesQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_upstream_repository_candidates.query.graphql';
import { createRouter } from 'ee/packages_and_registries/artifact_registry/router';
import {
  BASE_PATH,
  ORGANIZATION_GID,
  mockUpstreamRepositoryCandidatePages,
  mockUpstreamRepositoryCandidatesResponse,
  mockUpstreamSources,
} from '../../mock_data';

Vue.use(VueApollo);

describe('ArtifactRegistryRepositoryForm', () => {
  let wrapper;

  const NEW_REPOSITORY = {
    format: 'DOCKER',
    name: '',
    description: '',
    visibility: 'PRIVATE',
  };

  const EXISTING_REPOSITORY = {
    format: 'MAVEN',
    name: 'my-repository',
    description: 'A hosted Maven repository',
    visibility: 'PRIVATE',
  };

  const REMOTE_REPOSITORY = { ...EXISTING_REPOSITORY, kind: 'REMOTE' };

  const findErrorsAlert = () => wrapper.findComponent(ErrorsAlert);
  const findNameInput = () => wrapper.findByTestId('repository-name');
  const findDescription = () => wrapper.findByTestId('repository-description');
  const findFormatListbox = () => wrapper.findComponentByTestId('repository-format');
  const findVisibilityRadios = () => wrapper.findAllComponents(GlFormRadio);
  const findVisibilityIcon = () => findVisibilityRadios().at(0).findComponent(GlIcon);
  const findFormatToggleLogo = () => wrapper.findComponentByTestId('repository-format-toggle-logo');
  const findSourceSection = () => wrapper.findComponent(RemoteSourceSection);
  const findUpstreamSection = () => wrapper.findComponent(UpstreamRepositoriesSection);
  const findSigningKeySection = () => wrapper.findComponent(SigningKeySection);
  const findSubmitButton = () => wrapper.findComponentByTestId('submit-repository');
  const findCancelButton = () => wrapper.findComponentByTestId('cancel-repository');
  const findFormatOptions = () =>
    findFormatListbox()
      .props('items')
      .map(({ value, text }) => [value, text]);

  const createComponent = ({ props = {}, ...options } = {}) => {
    wrapper = mountExtended(RepositoryForm, {
      router: createRouter(BASE_PATH),
      propsData: {
        repository: NEW_REPOSITORY,
        submitText: 'Create repository',
        ...props,
      },
      attachTo: document.body,
      ...options,
    });
  };

  const updateForm = async ({ name, description } = {}) => {
    await findNameInput().setValue(name);
    await findDescription().setValue(description);
    await waitForPromises();
  };

  const submitForm = async () => {
    await wrapper.find('form').trigger('submit');
    await waitForPromises();
  };

  const lastSubmitPayload = () => wrapper.emitted('submit')?.at(-1)[0];

  describe('whichever action wraps it', () => {
    beforeEach(() => {
      createComponent();
    });

    it('labels the submit button with the verb the wrapper supplies', () => {
      expect(findSubmitButton().text()).toBe('Create repository');
    });

    it('cancels back to the repositories list', () => {
      expect(findCancelButton().props('to')).toEqual({ name: 'repositories_list' });
    });

    // Where cancel goes depends on where the flow started, which only the page hosting
    // the form knows, so the list is a default rather than the one answer.
    it('cancels to the route the wrapper supplies instead', () => {
      const cancelRoute = { name: 'repository_detail', params: { id: 'payment-core' } };

      createComponent({ props: { cancelRoute } });

      expect(findCancelButton().props('to')).toEqual(cancelRoute);
    });

    // Private is the only visibility the beta supports, so the control is off unless a
    // wrapper asks for it.
    it('offers no visibility control', () => {
      expect(findVisibilityRadios()).toHaveLength(0);
    });

    it('renders no errors until the wrapper hands it some', () => {
      expect(findErrorsAlert().props('errors')).toEqual([]);
    });
  });

  describe('when the wrapper asks for the visibility control', () => {
    beforeEach(() => {
      createComponent({ props: { showVisibility: true } });
    });

    it('offers private as the only visibility', () => {
      expect(findVisibilityRadios()).toHaveLength(1);
      expect(findVisibilityRadios().at(0).props('value')).toBe('PRIVATE');
      expect(findVisibilityRadios().at(0).text()).toContain('Private');
    });

    it('gives the visibility its icon and the consequence of choosing it', () => {
      expect(findVisibilityIcon().props('name')).toBe('lock');
      expect(findVisibilityRadios().at(0).text()).toContain(
        'Access is limited to members with explicit permissions only.',
      );
    });

    it('sends the visibility it collected', async () => {
      await updateForm({ name: 'my-repository', description: 'A hosted repository' });
      await submitForm();

      expect(lastSubmitPayload()).toMatchObject({ visibility: 'PRIVATE' });
    });
  });

  describe('while the wrapper is submitting', () => {
    beforeEach(() => {
      createComponent({ props: { submitting: true } });
    });

    it('shows the submit button as loading and blocks the cancel', () => {
      expect(findSubmitButton().props('loading')).toBe(true);
      expect(findCancelButton().props('disabled')).toBe(true);
    });
  });

  describe('when the wrapper hands it errors', () => {
    beforeEach(() => {
      createComponent({ props: { errorMessages: ['Name has already been taken.'] } });
    });

    it('renders them above the fields', () => {
      expect(findErrorsAlert().props('errors')).toEqual(['Name has already been taken.']);
    });

    describe('when the alert is dismissed', () => {
      beforeEach(() => {
        findErrorsAlert().vm.$emit('dismiss');
      });

      it('asks the wrapper to clear them', () => {
        expect(wrapper.emitted('dismiss-errors')).toHaveLength(1);
      });
    });
  });

  describe('format field', () => {
    beforeEach(() => {
      createComponent();
    });

    it('offers the MVP formats', () => {
      expect(findFormatOptions()).toEqual([
        ['DOCKER', 'Docker'],
        ['MAVEN', 'Maven'],
        ['NPM', 'npm'],
        ['OCI', 'OCI'],
      ]);
    });

    it('opens on the format the wrapper seeded it with', () => {
      expect(findFormatListbox().props('selected')).toBe('DOCKER');
      expect(findFormatListbox().props('toggleText')).toBe('Docker');
    });

    it('says the format is fixed once the repository exists', () => {
      expect(wrapper.text()).toContain(
        'The format cannot be changed after the repository is created.',
      );
    });

    it.each(['HOSTED', 'REMOTE'])('says nothing about source formats on a %s create', (kind) => {
      createComponent({ props: { kind, createMode: true } });

      expect(wrapper.text()).not.toContain('Upstream repositories must use the same format.');
    });

    it('keeps the logo of the chosen format on the closed toggle', async () => {
      expect(findFormatToggleLogo().props('format')).toBe('DOCKER');

      findFormatListbox().vm.$emit('select', 'MAVEN');
      await waitForPromises();

      expect(findFormatToggleLogo().props('format')).toBe('MAVEN');
    });

    it.each(['DOCKER', 'MAVEN', 'NPM', 'OCI'])('pairs %s with its own logo', (format) => {
      const option = wrapper.findByTestId(`listbox-item-${format}`);

      expect(option.findComponent(FormatLogo).props('format')).toBe(format);
    });

    it('submits the chosen format', async () => {
      findFormatListbox().vm.$emit('select', 'NPM');
      await updateForm({ name: 'my-repository' });
      await submitForm();

      expect(lastSubmitPayload()).toMatchObject({ format: 'NPM' });
    });
  });

  describe.each([
    ['DEBIAN', 'Debian'],
    ['GO', 'Go'],
    ['RPM', 'RPM'],
  ])('format field offering the hosted-only %s with its feature flag on', (format, label) => {
    const provide = {
      glFeatures: { artifactRegistryGoDebianRpm: true },
    };

    it('offers it on a hosted create', () => {
      createComponent({ props: { kind: 'HOSTED', createMode: true }, provide });

      expect(findFormatOptions()).toContainEqual([format, label]);
    });

    it.each(['REMOTE', 'VIRTUAL'])('does not offer it on a %s create', (kind) => {
      createComponent({ props: { kind, createMode: true }, provide });

      expect(findFormatOptions().map(([value]) => value)).not.toContain(format);
    });
  });

  describe('format field with no format seeded', () => {
    beforeEach(() => {
      createComponent({ props: { repository: { ...NEW_REPOSITORY, format: null } } });
    });

    it('asks for a format instead of picking one', () => {
      expect(findFormatListbox().props('selected')).toBe(null);
      expect(findFormatListbox().props('toggleText')).toBe('Select a format');
      expect(findFormatToggleLogo().exists()).toBe(false);
    });

    it('refuses the submission until a format is chosen', async () => {
      await updateForm({ name: 'my-repository' });
      await submitForm();

      expect(wrapper.emitted('submit')).toBeUndefined();
      expect(wrapper.text()).toContain('Format is required.');
    });

    it('marks the format toggle invalid once a submission is refused', async () => {
      const findToggle = () => findFormatListbox().find('[role="combobox"]');

      expect(findToggle().attributes('aria-invalid')).toBeUndefined();

      await updateForm({ name: 'my-repository' });
      await submitForm();

      expect(findToggle().attributes('aria-invalid')).toBe('true');
      expect(findToggle().classes()).toContain('!gl-border-control-error');
    });

    describe('when the list closes without a choice', () => {
      beforeEach(async () => {
        findFormatListbox().vm.$emit('hidden');
        await waitForPromises();
      });

      it('validates the format', () => {
        expect(wrapper.text()).toContain('Format is required.');
      });
    });

    it.each(['REMOTE', 'VIRTUAL'])(
      'holds back the format-bound section on a %s create until a format is chosen',
      async (kind) => {
        createComponent({
          props: { repository: { ...NEW_REPOSITORY, format: null }, kind, createMode: true },
        });
        const findSection = kind === 'REMOTE' ? findSourceSection : findUpstreamSection;

        expect(findSection().exists()).toBe(false);

        findFormatListbox().vm.$emit('select', 'MAVEN');
        await waitForPromises();

        expect(findSection().props('format')).toBe('MAVEN');
      },
    );
  });

  describe('name field', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows an example name and the rules it has to satisfy', () => {
      expect(findNameInput().attributes('placeholder')).toBe('my-hosted-repository');
      expect(wrapper.text()).toContain(
        'Lowercase letters, numbers, periods (.), hyphens (-), and underscores (_). Start and end with a letter or number. The repository name cannot be changed after creation.',
      );
    });

    it('requires a name', async () => {
      await updateForm({ name: '' });
      await submitForm();

      expect(wrapper.text()).toContain('Repository name is required.');
      expect(wrapper.emitted('submit')).toBeUndefined();
    });

    it.each(['-', '?', 'UPPERCASE', 'trailing-', '.leading', 'has space', 'sla/sh'])(
      'rejects %p before it reaches the wrapper',
      async (name) => {
        await updateForm({ name });
        await submitForm();

        expect(wrapper.text()).toContain(
          'Name must use lowercase letters, digits, periods, underscores, and hyphens, and start and end with a letter or digit.',
        );
        expect(wrapper.emitted('submit')).toBeUndefined();
      },
    );

    it.each(['a', 'my-repo', 'my.repo_1', '0abc'])('accepts %p', async (name) => {
      await updateForm({ name });
      await submitForm();

      expect(lastSubmitPayload()).toMatchObject({ name });
    });

    it('rejects a name longer than 255 characters', async () => {
      await updateForm({ name: 'a'.repeat(256) });
      await submitForm();

      expect(wrapper.text()).toContain('Name cannot be longer than 255 characters.');
      expect(wrapper.emitted('submit')).toBeUndefined();
    });
  });

  describe.each([
    ['HOSTED', 'my-hosted-repository'],
    ['REMOTE', 'my-remote-repository'],
    ['VIRTUAL', 'my-virtual-repository'],
  ])('the name field on a %s form', (kind, placeholder) => {
    beforeEach(() => {
      createComponent({ props: { kind } });
    });

    it('names the kind in the example name', () => {
      expect(findNameInput().attributes('placeholder')).toBe(placeholder);
    });
  });

  describe('description field', () => {
    beforeEach(() => {
      createComponent();
    });

    it('counts down the remaining description characters', async () => {
      expect(wrapper.text()).toContain('1024 characters remaining.');

      await updateForm({ description: 'a'.repeat(24) });

      expect(wrapper.text()).toContain('1000 characters remaining.');

      await updateForm({ description: 'a'.repeat(1025) });

      expect(wrapper.text()).toContain('1 character over limit.');
    });

    it('rejects a description longer than 1024 characters', async () => {
      await updateForm({ name: 'my-repository', description: 'a'.repeat(1025) });
      await submitForm();

      expect(wrapper.text()).toContain('Description cannot be longer than 1024 characters.');
      expect(wrapper.emitted('submit')).toBeUndefined();
    });
  });

  describe('when the name is read-only and the format is hidden', () => {
    beforeEach(() => {
      createComponent({
        props: {
          repository: EXISTING_REPOSITORY,
          submitText: 'Save changes',
          nameReadonly: true,
          showFormat: false,
        },
      });
    });

    it('does not offer the format at all, because it cannot be changed', () => {
      expect(findFormatListbox().exists()).toBe(false);
    });

    // Read-only rather than disabled, so the field a viewer cannot change is still one
    // they can reach with the keyboard and hear read out.
    it('shows the name without offering to change it', () => {
      expect(findNameInput().element.value).toBe('my-repository');
      expect(findNameInput().element.readOnly).toBe(true);
      expect(findNameInput().element.disabled).toBe(false);
    });

    it('prefills the description it was given', () => {
      expect(findDescription().element.value).toBe('A hosted Maven repository');
    });

    it('submits without the format, and without validating the untouched name', async () => {
      await submitForm();

      expect(lastSubmitPayload()).toEqual({
        name: 'my-repository',
        description: 'A hosted Maven repository',
      });
    });
  });

  describe('when the repository has no description', () => {
    beforeEach(() => {
      createComponent({
        props: {
          repository: { ...EXISTING_REPOSITORY, description: null },
          nameReadonly: true,
          showFormat: false,
        },
      });
    });

    it('renders an empty field rather than the string "null"', () => {
      expect(findDescription().element.value).toBe('');
    });
  });

  describe('the remote source section', () => {
    it('renders it for a remote repository, seeded from what the read resolved', () => {
      const settings = { url: 'https://repo.example.com/maven2' };

      createComponent({ props: { repository: { ...REMOTE_REPOSITORY, settings } } });

      expect(findSourceSection().props()).toEqual({
        format: 'MAVEN',
        // The repository-scoped probe is addressed by name, and the stored name is the one
        // that names a repository Artifact Registry has.
        name: 'my-repository',
        settings,
        createMode: false,
      });
    });

    describe('when the read resolved no settings', () => {
      beforeEach(() => {
        createComponent({ props: { repository: REMOTE_REPOSITORY } });
      });

      it('seeds it empty', () => {
        expect(findSourceSection().props('settings')).toEqual({});
      });
    });

    it('renders it after the common fields and before the actions', () => {
      createComponent({ props: { repository: REMOTE_REPOSITORY } });

      const order = wrapper
        .findAll('[data-testid]')
        .wrappers.map((element) => element.attributes('data-testid'))
        .filter((testId) =>
          ['repository-name', 'remote-source-section', 'submit-repository'].includes(testId),
        );

      expect(order).toEqual(['repository-name', 'remote-source-section', 'submit-repository']);
    });

    it('renders none for a hosted repository', () => {
      createComponent({ props: { repository: { ...EXISTING_REPOSITORY, kind: 'HOSTED' } } });

      expect(findSourceSection().exists()).toBe(false);
    });

    it('renders it in create mode on a create form for a remote kind', () => {
      createComponent({ props: { repository: NEW_REPOSITORY, kind: 'REMOTE', createMode: true } });

      expect(findSourceSection().props('createMode')).toBe(true);
    });

    it('follows the format control in create mode', async () => {
      createComponent({ props: { repository: NEW_REPOSITORY, kind: 'REMOTE', createMode: true } });

      findFormatListbox().vm.$emit('select', 'NPM');
      await waitForPromises();

      expect(findSourceSection().props('format')).toBe('NPM');
    });
  });

  describe('the RPM signing key section', () => {
    const RPM_REPOSITORY = { ...NEW_REPOSITORY, format: 'RPM' };
    const HOSTED_CREATE = { repository: RPM_REPOSITORY, kind: 'HOSTED', createMode: true };
    const STORED_KEY = { signingKeyId: 'key-1', signingKeyFingerprint: 'FEDCBA98' };
    const HOSTED_EDIT = {
      repository: {
        ...EXISTING_REPOSITORY,
        format: 'RPM',
        kind: 'HOSTED',
        rpmSettings: STORED_KEY,
      },
      nameReadonly: true,
    };
    const validate = jest.fn();

    const createWithSection = ({
      props = HOSTED_CREATE,
      glFeatures = { artifactRegistryGoDebianRpm: true },
    } = {}) =>
      createComponent({
        props,
        provide: { glFeatures },
        stubs: {
          SigningKeySection: stubComponent(SigningKeySection, {
            methods: { validate },
          }),
        },
      });

    beforeEach(() => {
      validate.mockReturnValue(true);
    });

    describe('when creating a hosted RPM repository with the flag on', () => {
      beforeEach(() => {
        createWithSection();
      });

      it('renders it, with no stored key and no repository to link to', () => {
        expect(findSigningKeySection().exists()).toBe(true);
        expect(findSigningKeySection().props()).toMatchObject({
          currentKey: null,
          repositoryName: null,
        });
      });

      it('tells the section the format is RPM', () => {
        expect(findSigningKeySection().props('format')).toBe('RPM');
      });
    });

    describe('when editing a hosted RPM repository that has a key', () => {
      beforeEach(() => {
        createWithSection({ props: HOSTED_EDIT });
      });

      it('renders it with the stored key, no rotation and the repository name', () => {
        expect(findSigningKeySection().props()).toMatchObject({
          currentKey: { id: 'key-1', fingerprint: 'FEDCBA98' },
          rotationInProgress: false,
          secondaryKey: null,
          repositoryName: 'my-repository',
        });
      });

      describe('and the section sends a key', () => {
        beforeEach(async () => {
          findSigningKeySection().vm.$emit('input', { signingKeyId: 'key-2' });
          await submitForm();
        });

        it('submits it', () => {
          expect(lastSubmitPayload()).toMatchObject({ rpmSettings: { signingKeyId: 'key-2' } });
        });
      });

      describe('and the section sends none', () => {
        beforeEach(async () => {
          findSigningKeySection().vm.$emit('input', null);
          await submitForm();
        });

        it('submits no key', () => {
          expect(lastSubmitPayload()).not.toHaveProperty('rpmSettings');
        });
      });
    });

    describe('when editing a hosted RPM repository whose secondary key has no fingerprint', () => {
      beforeEach(() => {
        createWithSection({
          props: {
            ...HOSTED_EDIT,
            repository: {
              ...HOSTED_EDIT.repository,
              rpmSettings: {
                ...STORED_KEY,
                secondarySigningKeyId: 'key-2',
                secondarySigningKeyFingerprint: null,
              },
            },
          },
        });
      });

      it('treats it as no rotation, as the repository page does', () => {
        expect(findSigningKeySection().props()).toMatchObject({
          rotationInProgress: false,
          secondaryKey: null,
        });
      });
    });

    describe('when editing a hosted RPM repository during a key rotation', () => {
      beforeEach(() => {
        createWithSection({
          props: {
            ...HOSTED_EDIT,
            repository: {
              ...HOSTED_EDIT.repository,
              rpmSettings: {
                ...STORED_KEY,
                secondarySigningKeyId: 'key-2',
                secondarySigningKeyFingerprint: '01234567',
              },
            },
          },
        });
      });

      it('tells the section a rotation is in progress, with the secondary key', () => {
        expect(findSigningKeySection().props()).toMatchObject({
          rotationInProgress: true,
          secondaryKey: { id: 'key-2', fingerprint: '01234567' },
        });
      });
    });

    describe.each`
      case                                           | props                                                                                                                              | glFeatures
      ${'the flag is off'}                           | ${HOSTED_CREATE}                                                                                                                   | ${{ artifactRegistryGoDebianRpm: false }}
      ${'the format differs'}                        | ${{ ...HOSTED_CREATE, repository: NEW_REPOSITORY }}                                                                                | ${{ artifactRegistryGoDebianRpm: true }}
      ${'the kind is remote'}                        | ${{ ...HOSTED_CREATE, kind: 'REMOTE' }}                                                                                            | ${{ artifactRegistryGoDebianRpm: true }}
      ${'editing a repository with no RPM settings'} | ${{ repository: { ...RPM_REPOSITORY, kind: 'HOSTED' } }}                                                                           | ${{ artifactRegistryGoDebianRpm: true }}
      ${'editing a repository with no stored key'}   | ${{ ...HOSTED_EDIT, repository: { ...HOSTED_EDIT.repository, rpmSettings: { signingKeyId: null, signingKeyFingerprint: null } } }} | ${{ artifactRegistryGoDebianRpm: true }}
      ${'editing with the flag off'}                 | ${HOSTED_EDIT}                                                                                                                     | ${{ artifactRegistryGoDebianRpm: false }}
      ${'editing a remote repository'}               | ${{ ...HOSTED_EDIT, repository: { ...HOSTED_EDIT.repository, kind: 'REMOTE' } }}                                                   | ${{ artifactRegistryGoDebianRpm: true }}
    `('when $case', ({ props, glFeatures }) => {
      beforeEach(() => {
        createWithSection({ props, glFeatures });
      });

      it('renders none', () => {
        expect(findSigningKeySection().exists()).toBe(false);
      });
    });

    describe('when the section passes', () => {
      beforeEach(async () => {
        createWithSection();
        await updateForm({ name: 'my-repository', description: '' });
        await submitForm();
      });

      it('submits', () => {
        expect(validate).toHaveBeenCalled();
        expect(lastSubmitPayload()).toMatchObject({ format: 'RPM', name: 'my-repository' });
      });
    });

    describe('when the section fails', () => {
      beforeEach(async () => {
        validate.mockReturnValue(false);
        createWithSection();
        await updateForm({ name: 'my-repository', description: '' });
        await submitForm();
      });

      it('does not submit, and keeps the submit button enabled', () => {
        expect(wrapper.emitted('submit')).toBeUndefined();
        expect(findSubmitButton().props('disabled')).toBe(false);
      });
    });

    it('hands the namespace permissions to the section', () => {
      const permissions = { createRepository: true };
      createWithSection({ props: { ...HOSTED_CREATE, permissions } });

      expect(findSigningKeySection().props('permissions')).toBe(permissions);
    });
  });

  describe('the Debian signing key section', () => {
    const DEBIAN_REPOSITORY = { ...NEW_REPOSITORY, format: 'DEBIAN' };
    const HOSTED_CREATE = { repository: DEBIAN_REPOSITORY, kind: 'HOSTED', createMode: true };
    const DEBIAN_FEATURES = { artifactRegistryGoDebianRpm: true };
    const STORED_KEY = { signingKeyId: 'key-1', signingKeyFingerprint: 'FEDCBA98' };
    const HOSTED_EDIT = {
      repository: {
        ...EXISTING_REPOSITORY,
        format: 'DEBIAN',
        kind: 'HOSTED',
        debianSettings: STORED_KEY,
      },
      nameReadonly: true,
    };
    const validate = jest.fn();

    const createWithSection = ({ props = HOSTED_CREATE, glFeatures = DEBIAN_FEATURES } = {}) =>
      createComponent({
        props,
        provide: { glFeatures },
        stubs: {
          SigningKeySection: stubComponent(SigningKeySection, { methods: { validate } }),
        },
      });

    const selectFormat = async (format) => {
      findFormatListbox().vm.$emit('select', format);
      await waitForPromises();
    };

    beforeEach(() => {
      validate.mockReturnValue(true);
    });

    describe('when creating a hosted Debian repository with the flag on', () => {
      beforeEach(() => {
        createWithSection();
      });

      it('renders it for Debian, with no stored key', () => {
        expect(findSigningKeySection().props()).toMatchObject({
          format: 'DEBIAN',
          currentKey: null,
        });
      });

      describe('and the section sends a key', () => {
        beforeEach(async () => {
          findSigningKeySection().vm.$emit('input', { signingKeyId: 'key-2' });
          await updateForm({ name: 'my-repository', description: '' });
          await submitForm();
        });

        it('submits it as debianSettings', () => {
          expect(validate).toHaveBeenCalled();
          expect(lastSubmitPayload()).toMatchObject({
            format: 'DEBIAN',
            debianSettings: { signingKeyId: 'key-2' },
          });
          expect(lastSubmitPayload()).not.toHaveProperty('rpmSettings');
        });
      });

      describe('and the section sends none', () => {
        beforeEach(async () => {
          findSigningKeySection().vm.$emit('input', null);
          await updateForm({ name: 'my-repository', description: '' });
          await submitForm();
        });

        it('submits no key', () => {
          expect(lastSubmitPayload()).toMatchObject({ format: 'DEBIAN' });
          expect(lastSubmitPayload()).not.toHaveProperty('debianSettings');
        });
      });
    });

    describe('when editing a hosted Debian repository that has a key', () => {
      beforeEach(() => {
        createWithSection({ props: HOSTED_EDIT });
      });

      it('renders it for Debian with the stored key and no rotation', () => {
        expect(findSigningKeySection().props()).toMatchObject({
          format: 'DEBIAN',
          currentKey: { id: 'key-1', fingerprint: 'FEDCBA98' },
          rotationInProgress: false,
        });
      });

      describe('and the section sends a key', () => {
        beforeEach(async () => {
          findSigningKeySection().vm.$emit('input', { signingKeyId: 'key-2' });
          await submitForm();
        });

        it('submits it as debianSettings', () => {
          expect(lastSubmitPayload()).toMatchObject({ debianSettings: { signingKeyId: 'key-2' } });
          expect(lastSubmitPayload()).not.toHaveProperty('rpmSettings');
        });
      });

      describe('and the section sends none', () => {
        beforeEach(async () => {
          findSigningKeySection().vm.$emit('input', null);
          await submitForm();
        });

        it('submits no key', () => {
          expect(lastSubmitPayload()).not.toHaveProperty('debianSettings');
        });
      });
    });

    describe('when editing a hosted Debian repository during a key rotation', () => {
      beforeEach(() => {
        createWithSection({
          props: {
            ...HOSTED_EDIT,
            repository: {
              ...HOSTED_EDIT.repository,
              debianSettings: {
                ...STORED_KEY,
                secondarySigningKeyId: 'key-2',
                secondarySigningKeyFingerprint: '01234567',
              },
            },
          },
        });
      });

      it('tells the section a rotation is in progress, with the secondary key', () => {
        expect(findSigningKeySection().props()).toMatchObject({
          rotationInProgress: true,
          secondaryKey: { id: 'key-2', fingerprint: '01234567' },
        });
      });
    });

    describe.each`
      format      | glFeatures
      ${'DOCKER'} | ${DEBIAN_FEATURES}
      ${'RPM'}    | ${DEBIAN_FEATURES}
    `(
      'when the format changes from Debian to $format after a key is chosen',
      ({ format, glFeatures }) => {
        beforeEach(async () => {
          createWithSection({ glFeatures });
          findSigningKeySection().vm.$emit('input', { signingKeyId: 'key-2' });
          await selectFormat(format);
          await updateForm({ name: 'my-repository', description: '' });
          await submitForm();
        });

        it('submits no Debian key, under either settings field', () => {
          expect(lastSubmitPayload()).toMatchObject({ format });
          expect(lastSubmitPayload()).not.toHaveProperty('debianSettings');
          expect(lastSubmitPayload()).not.toHaveProperty('rpmSettings');
        });
      },
    );

    describe.each`
      case                                              | props                                                                                  | glFeatures
      ${'the flag is off'}                              | ${HOSTED_CREATE}                                                                       | ${{}}
      ${'the format differs'}                           | ${{ ...HOSTED_CREATE, repository: NEW_REPOSITORY }}                                    | ${DEBIAN_FEATURES}
      ${'the kind is remote'}                           | ${{ ...HOSTED_CREATE, kind: 'REMOTE' }}                                                | ${DEBIAN_FEATURES}
      ${'the kind is virtual'}                          | ${{ ...HOSTED_CREATE, kind: 'VIRTUAL' }}                                               | ${DEBIAN_FEATURES}
      ${'editing a Debian repository with no settings'} | ${{ ...HOSTED_EDIT, repository: { ...HOSTED_EDIT.repository, debianSettings: null } }} | ${DEBIAN_FEATURES}
      ${'editing with the flag off'}                    | ${HOSTED_EDIT}                                                                         | ${{}}
    `('when $case', ({ props, glFeatures }) => {
      beforeEach(() => {
        createWithSection({ props, glFeatures });
      });

      it('renders none', () => {
        expect(findSigningKeySection().exists()).toBe(false);
      });
    });

    describe('when the section fails', () => {
      beforeEach(async () => {
        validate.mockReturnValue(false);
        createWithSection();
        await updateForm({ name: 'my-repository', description: '' });
        await submitForm();
      });

      it('does not submit', () => {
        expect(validate).toHaveBeenCalled();
        expect(wrapper.emitted('submit')).toBeUndefined();
      });
    });

    it('hands the namespace permissions to the section', () => {
      const permissions = { createRepository: true };
      createWithSection({ props: { ...HOSTED_CREATE, permissions } });

      expect(findSigningKeySection().props('permissions')).toBe(permissions);
    });
  });

  describe('when the kind is virtual', () => {
    const VIRTUAL_CREATE = { kind: 'VIRTUAL', createMode: true };

    it('keeps the immutability note and adds the rule the sources have to satisfy', () => {
      createComponent({ props: VIRTUAL_CREATE });

      expect(wrapper.text()).toContain(
        'The format cannot be changed after the repository is created. Upstream repositories must use the same format.',
      );
    });

    it('offers no remote source section, because a virtual repository carries no settings', () => {
      createComponent({ props: VIRTUAL_CREATE });

      expect(findSourceSection().exists()).toBe(false);
    });

    it('renders the format, the name and the description, and submits them with an empty list', async () => {
      createComponent({ props: VIRTUAL_CREATE });
      await updateForm({ name: 'my-repository', description: 'A virtual repository' });
      await submitForm();

      expect(findFormatListbox().exists()).toBe(true);
      expect(lastSubmitPayload()).toEqual({
        format: 'DOCKER',
        name: 'my-repository',
        description: 'A virtual repository',
        upstreamRepositoryIds: [],
      });
    });

    it('hands the card the error and the failed read the wrapper reports', () => {
      createComponent({
        props: {
          ...VIRTUAL_CREATE,
          upstreamSubmitError: 'Upstream repository cannot be associated.',
          upstreamLoadFailed: true,
        },
      });

      expect(findUpstreamSection().props()).toMatchObject({
        submitError: 'Upstream repository cannot be associated.',
        loadFailed: true,
      });
    });

    it('hands the card no error and no failed read until the wrapper reports one', () => {
      createComponent({ props: VIRTUAL_CREATE });

      expect(findUpstreamSection().props()).toMatchObject({ submitError: '', loadFailed: false });
    });

    it('mounts the upstream repositories card after the common fields', () => {
      createComponent({ props: VIRTUAL_CREATE });

      const order = wrapper
        .findAll('[data-testid]')
        .wrappers.map((element) => element.attributes('data-testid'))
        .filter((testId) =>
          ['repository-name', 'upstream-repositories-section', 'submit-repository'].includes(
            testId,
          ),
        );

      expect(order).toEqual([
        'repository-name',
        'upstream-repositories-section',
        'submit-repository',
      ]);
    });

    it('mounts it for a stored virtual repository the wrapper is editing', () => {
      createComponent({
        props: { repository: { ...EXISTING_REPOSITORY, kind: 'VIRTUAL' }, showFormat: false },
      });

      expect(findUpstreamSection().exists()).toBe(true);
    });

    it.each(['HOSTED', 'REMOTE'])('mounts none on a %s create', (kind) => {
      createComponent({ props: { kind, createMode: true } });

      expect(findUpstreamSection().exists()).toBe(false);
    });

    it('hands the card the format the user chose', async () => {
      createComponent({ props: VIRTUAL_CREATE });

      findFormatListbox().vm.$emit('select', 'NPM');
      await waitForPromises();

      expect(findUpstreamSection().props('format')).toBe('NPM');
    });

    describe('when the wrapper supplies no list', () => {
      beforeEach(() => {
        createComponent({ props: VIRTUAL_CREATE });
      });

      it('seeds the card empty', () => {
        expect(findUpstreamSection().props('sources')).toEqual([]);
      });
    });

    describe('when the user picks another format', () => {
      beforeEach(async () => {
        createComponent({
          props: { ...VIRTUAL_CREATE, upstreamRepositories: mockUpstreamSources },
        });
        findFormatListbox().vm.$emit('select', 'NPM');
        await waitForPromises();
      });

      it('discards the listed sources', () => {
        expect(findUpstreamSection().props('sources')).toEqual([]);
      });
    });

    describe('when the user picks the format already chosen', () => {
      beforeEach(async () => {
        createComponent({
          props: { ...VIRTUAL_CREATE, upstreamRepositories: mockUpstreamSources },
        });
        findFormatListbox().vm.$emit('select', 'DOCKER');
        await waitForPromises();
      });

      it('keeps the listed sources', () => {
        expect(findUpstreamSection().props('sources')).toEqual(mockUpstreamSources);
      });
    });
  });

  describe('the ordered upstream list the virtual form holds', () => {
    const PICKED_SOURCES = [
      {
        id: 'c1000000-0000-4000-8000-000000000001',
        name: 'platform-libs',
        kind: 'HOSTED',
        url: null,
        sizeBytes: '4096',
      },
      {
        id: 'c1000000-0000-4000-8000-000000000002',
        name: 'maven-central',
        kind: 'REMOTE',
        url: 'https://repo1.maven.org/maven2',
        sizeBytes: null,
      },
    ];

    const findSourceNames = () =>
      findUpstreamSection()
        .props('sources')
        .map(({ name }) => name);

    const submitWithName = async () => {
      await updateForm({ name: 'my-repository', description: '' });
      await submitForm();
    };

    beforeEach(() => {
      createComponent({
        props: {
          kind: 'VIRTUAL',
          createMode: true,
          upstreamRepositories: mockUpstreamSources,
        },
      });
    });

    it('seeds the card with the list the wrapper supplied', () => {
      expect(findSourceNames()).toEqual([
        'maven-central-proxy',
        'payments-releases',
        'platform-snapshots',
      ]);
    });

    it.each([
      [{ from: 2, to: 0 }, ['platform-snapshots', 'maven-central-proxy', 'payments-releases']],
      [{ from: 0, to: 1 }, ['payments-releases', 'maven-central-proxy', 'platform-snapshots']],
      [{ from: 0, to: 2 }, ['payments-releases', 'platform-snapshots', 'maven-central-proxy']],
    ])('reorders the list on %p', async (move, expected) => {
      findUpstreamSection().vm.$emit('move', move);
      await nextTick();

      expect(findSourceNames()).toEqual(expected);
    });

    it.each([
      [0, ['payments-releases', 'platform-snapshots']],
      [1, ['maven-central-proxy', 'platform-snapshots']],
      [2, ['maven-central-proxy', 'payments-releases']],
    ])('drops the row a removal of index %i names', async (index, expected) => {
      findUpstreamSection().vm.$emit('remove', index);
      await nextTick();

      expect(findSourceNames()).toEqual(expected);
    });

    it('leaves the array the wrapper supplied untouched, so every edit is a new list', async () => {
      findUpstreamSection().vm.$emit('move', { from: 2, to: 0 });
      await nextTick();
      findUpstreamSection().vm.$emit('remove', 0);
      await nextTick();

      expect(mockUpstreamSources.map(({ name }) => name)).toEqual([
        'maven-central-proxy',
        'payments-releases',
        'platform-snapshots',
      ]);
    });

    it('holds the ids in the order it was given them', () => {
      expect(
        findUpstreamSection()
          .props('sources')
          .map(({ id }) => id),
      ).toEqual([
        'd1000000-0000-4000-8000-000000000001',
        'd1000000-0000-4000-8000-000000000002',
        'd1000000-0000-4000-8000-000000000003',
      ]);
    });

    it('holds the ids in the order left by a move and a removal', async () => {
      findUpstreamSection().vm.$emit('move', { from: 2, to: 0 });
      await nextTick();
      findUpstreamSection().vm.$emit('remove', 1);
      await nextTick();

      expect(
        findUpstreamSection()
          .props('sources')
          .map(({ id }) => id),
      ).toEqual(['d1000000-0000-4000-8000-000000000003', 'd1000000-0000-4000-8000-000000000002']);
    });

    it('submits the ids in the order it holds them', async () => {
      await submitWithName();

      expect(lastSubmitPayload().upstreamRepositoryIds).toEqual([
        'd1000000-0000-4000-8000-000000000001',
        'd1000000-0000-4000-8000-000000000002',
        'd1000000-0000-4000-8000-000000000003',
      ]);
    });

    it('submits the ids in the order a move and a removal left them', async () => {
      findUpstreamSection().vm.$emit('move', { from: 2, to: 0 });
      await nextTick();
      findUpstreamSection().vm.$emit('remove', 1);
      await nextTick();
      await submitWithName();

      expect(lastSubmitPayload().upstreamRepositoryIds).toEqual([
        'd1000000-0000-4000-8000-000000000003',
        'd1000000-0000-4000-8000-000000000002',
      ]);
    });

    it('appends the rows the picker confirmed, after the ones already listed', async () => {
      findUpstreamSection().vm.$emit('add', PICKED_SOURCES);
      await nextTick();

      expect(findSourceNames()).toEqual([
        'maven-central-proxy',
        'payments-releases',
        'platform-snapshots',
        'platform-libs',
        'maven-central',
      ]);
    });

    it('appends the rows of a second confirm after the first', async () => {
      findUpstreamSection().vm.$emit('add', [PICKED_SOURCES[0]]);
      await nextTick();
      findUpstreamSection().vm.$emit('add', [PICKED_SOURCES[1]]);
      await nextTick();

      expect(findSourceNames()).toEqual([
        'maven-central-proxy',
        'payments-releases',
        'platform-snapshots',
        'platform-libs',
        'maven-central',
      ]);
    });

    it('holds the appended rows whole, so the card can render every field of them', async () => {
      findUpstreamSection().vm.$emit('add', PICKED_SOURCES);
      await nextTick();

      expect(findUpstreamSection().props('sources').slice(3)).toEqual(PICKED_SOURCES);
    });

    it('leaves the array the wrapper supplied untouched after an add', async () => {
      findUpstreamSection().vm.$emit('add', PICKED_SOURCES);
      await nextTick();

      expect(mockUpstreamSources).toHaveLength(3);
    });
  });

  describe('when an upstream is picked and the form is submitted straight away', () => {
    beforeEach(async () => {
      const candidates = jest
        .fn()
        .mockResolvedValue(
          mockUpstreamRepositoryCandidatesResponse(mockUpstreamRepositoryCandidatePages[0]),
        );

      createComponent({
        props: { kind: 'VIRTUAL', createMode: true },
        apolloProvider: createMockApollo([[getUpstreamRepositoryCandidatesQuery, candidates]]),
        provide: { organizationGid: ORGANIZATION_GID },
      });

      await wrapper.findByTestId('add-upstream-repository').trigger('click');
      await waitForPromises();
      await wrapper
        .findAllByTestId('candidate-name')
        .wrappers.find((candidate) => candidate.text() === 'platform-libs')
        .trigger('click');
      await updateForm({ name: 'my-repository', description: '' });
      await submitForm();
    });

    it('submits the pick with no click on an Add button', () => {
      expect(lastSubmitPayload().upstreamRepositoryIds).toEqual([
        'c1000000-0000-4000-8000-000000000001',
      ]);
    });
  });

  describe('the submit payload of a kind that takes no upstream list', () => {
    it('carries none on a hosted create', async () => {
      createComponent({ props: { kind: 'HOSTED', createMode: true } });
      await updateForm({ name: 'my-repository', description: 'A hosted repository' });
      await submitForm();

      expect(lastSubmitPayload()).toEqual({
        format: 'DOCKER',
        name: 'my-repository',
        description: 'A hosted repository',
      });
    });

    it('carries none on a remote create', async () => {
      createComponent({ props: { kind: 'REMOTE', createMode: true } });
      await wrapper.findByTestId('remote-source-url').setValue('https://repo.example.com');
      await updateForm({ name: 'my-repository', description: 'A remote repository' });
      await submitForm();

      expect(lastSubmitPayload()).toEqual({
        format: 'DOCKER',
        name: 'my-repository',
        description: 'A remote repository',
        settings: { url: 'https://repo.example.com' },
      });
    });
  });

  describe('the fields Artifact Registry requires', () => {
    const findNameTextbox = () => wrapper.findByRole('textbox', { name: 'Repository name' });
    const findFormatCombobox = () => findFormatListbox().find('[role="combobox"]');

    it('announces the name and the format as required on a create', () => {
      createComponent();

      expect(findNameTextbox().attributes('aria-required')).toBe('true');
      expect(findFormatCombobox().attributes('aria-required')).toBe('true');
    });

    it('announces nothing required on an edit, whose name and format are immutable', () => {
      createComponent({
        props: { repository: EXISTING_REPOSITORY, nameReadonly: true, showFormat: false },
      });

      expect(findNameTextbox().attributes('aria-required')).toBeUndefined();
      expect(findFormatListbox().exists()).toBe(false);
    });
  });

  describe('every submit attempt', () => {
    describe('when the form is valid', () => {
      beforeEach(async () => {
        createComponent();
        await updateForm({ name: 'my-repository', description: '' });
        await submitForm();
      });

      it('asks the wrapper to drop its errors, and submits', () => {
        expect(wrapper.emitted('dismiss-errors')).toHaveLength(1);

        expect(wrapper.emitted('submit')).toHaveLength(1);
      });
    });

    describe('when the section rejects the attempt', () => {
      beforeEach(async () => {
        createComponent({ props: { repository: REMOTE_REPOSITORY, nameReadonly: true } });
        await submitForm();
      });

      it('asks the wrapper to drop its errors, and does not submit', () => {
        expect(wrapper.emitted('dismiss-errors')).toHaveLength(1);
        expect(wrapper.emitted('submit')).toBeUndefined();
      });
    });
  });

  describe('the submit button', () => {
    it('is enabled, with no description, while the registry is writable', () => {
      createComponent();

      expect(findSubmitButton().props('disabled')).toBe(false);
      expect(findSubmitButton().attributes('aria-describedby')).toBeUndefined();
    });

    it('is disabled while the registry is read-only, and points at the read-only alert', () => {
      createComponent({ provide: { isRegistryReadOnly: true } });

      expect(findSubmitButton().props('disabled')).toBe(true);
      expect(findSubmitButton().attributes('aria-describedby')).toBe(
        'artifact-registry-read-only-alert',
      );
    });
  });
});
