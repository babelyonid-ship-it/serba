import { GlBadge, GlFormGroup, GlFormInput, GlLabel } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import ReviewVariablesStep from 'ee/ci/secrets/components/ci_variables_migration/review_variables_step.vue';
import SecretBranchListbox from 'ee/ci/secrets/components/ci_variables_migration/secret_branch_listbox.vue';

describe('ReviewVariablesStep', () => {
  let wrapper;

  const row = (overrides) => ({
    id: 'gid://gitlab/Ci::Variable/1',
    key: 'API_KEY',
    environmentScope: '*',
    isProtected: false,
    defaultName: 'API_KEY',
    name: 'API_KEY',
    branch: '*',
    jobNames: [],
    ...overrides,
  });

  const createComponent = ({ rows = [row()], errors = {} } = {}) => {
    wrapper = mountExtended(ReviewVariablesStep, {
      propsData: { rows, errors, branchOptions: ['main'] },
      stubs: { SecretBranchListbox: true },
    });
  };

  const findRow = (index = 0) => wrapper.findAllByTestId('review-row').at(index);
  const findFormGroup = (index = 0) => findRow(index).findComponent(GlFormGroup);
  const findInput = (index = 0) => findRow(index).findComponent(GlFormInput);

  describe('a variable for every environment and branch', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows the environment and branches of the variable', () => {
      expect(findRow().findComponent(GlLabel).props('title')).toBe('env::All (default)');
      expect(findRow().findComponent(GlBadge).text()).toBe('All (default)');
    });

    it('labels the name input with the key and environment', () => {
      expect(wrapper.findByLabelText('Secret name for API_KEY, All (default)').element).toBe(
        findInput().find('input').element,
      );
    });

    it('shows no help text for a name that is the key', () => {
      expect(findFormGroup().props('description')).toBe(null);
    });

    it('emits the edited name', async () => {
      await findInput().vm.$emit('input', 'NEW_NAME');

      expect(wrapper.emitted('update-name')).toEqual([
        [{ id: 'gid://gitlab/Ci::Variable/1', name: 'NEW_NAME' }],
      ]);
    });

    it('emits the chosen branch', async () => {
      await findRow().findComponent(SecretBranchListbox).vm.$emit('select', 'main');

      expect(wrapper.emitted('update-branch')).toEqual([
        [{ id: 'gid://gitlab/Ci::Variable/1', branch: 'main' }],
      ]);
    });
  });

  it('shows a protected variable as protected', () => {
    createComponent({ rows: [row({ isProtected: true, environmentScope: 'production' })] });

    expect(findRow().findComponent(GlLabel).props('title')).toBe('env::production');
    expect(findRow().findComponent(GlBadge).text()).toBe('Protected only');
  });

  it('explains a numbered default', () => {
    createComponent({ rows: [row({ defaultName: 'API_KEY_2', name: 'API_KEY_2' })] });

    expect(findFormGroup().props()).toMatchObject({
      description: 'Secret name must be unique.',
      state: null,
    });
  });

  it('shows the name error', () => {
    createComponent({
      rows: [row({ name: 'API-KEY' })],
      errors: {
        'gid://gitlab/Ci::Variable/1': { message: 'Use only letters, digits, and underscores.' },
      },
    });

    expect(findFormGroup().props()).toMatchObject({
      invalidFeedback: 'Use only letters, digits, and underscores.',
      state: false,
    });
    expect(findInput().props('state')).toBe(false);
  });

  describe('when a numbered default has an error', () => {
    beforeEach(() => {
      createComponent({
        rows: [row({ defaultName: 'API_KEY_2', name: 'API_KEY' })],
        errors: {
          'gid://gitlab/Ci::Variable/1': { message: 'Another secret in this list has this name.' },
        },
      });
    });

    it('shows the error instead of the explanation', () => {
      expect(findFormGroup().props()).toMatchObject({
        description: null,
        invalidFeedback: 'Another secret in this list has this name.',
        state: false,
      });
    });
  });

  it('lists the jobs that use each variable', () => {
    createComponent({
      rows: [
        row({ jobNames: ['build', 'deploy'] }),
        row({ id: 'gid://gitlab/Ci::Variable/2', key: 'UNUSED' }),
        row({ id: 'gid://gitlab/Ci::Variable/3', key: 'TIMED_OUT', jobNames: null }),
      ],
    });

    expect(
      findRow(0)
        .findAll('li')
        .wrappers.map((item) => item.text()),
    ).toEqual(['build', 'deploy']);
    expect(findRow(1).text()).toContain('No jobs');
    expect(findRow(2).text()).toContain("Couldn't check the jobs. Reload the page and try again.");
  });
});
