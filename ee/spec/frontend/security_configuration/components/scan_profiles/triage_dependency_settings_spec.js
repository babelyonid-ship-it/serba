import { GlToggle } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import StringListTokenSelector from 'ee/security_configuration/components/scan_profiles/string_list_token_selector.vue';
import TriageDependencySettings from 'ee/security_configuration/components/scan_profiles/triage_dependency_settings.vue';

describe('TriageDependencySettings', () => {
  let wrapper;

  const settings = {
    severityLevel: 'HIGH',
    upgradePolicy: 'MINOR',
    openMergeRequestsLimit: 30,
    cooldown: 7,
    runnerTags: ['docker', 'linux'],
    batchUpdates: true,
    maxUpdatesPerBatch: 10,
  };

  const createComponent = ({
    overrides = {},
    errors = {},
    disabled = false,
    batchUpdatesFlag = true,
  } = {}) => {
    wrapper = mountExtended(TriageDependencySettings, {
      propsData: { settings: { ...settings, ...overrides }, errors, disabled },
      provide: { glFeatures: { dependencyManagementBatchUpdatesSettings: batchUpdatesFlag } },
    });
  };

  const findUpgradePolicy = () => wrapper.findComponentByTestId('upgrade-policy-radios');
  const findCooldown = () => wrapper.findComponentByTestId('cooldown-input');
  const findOpenMergeRequests = () => wrapper.findComponentByTestId('open-merge-requests-input');
  const findRunnerTags = () => wrapper.findComponent(StringListTokenSelector);
  const findBatchUpdates = () => wrapper.findComponent(GlToggle);
  const findMaxUpdates = () => wrapper.findComponentByTestId('max-updates-input');
  const lastChange = () => wrapper.emitted('change').at(-1)[0];

  describe('with the stored settings', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows the upgrade policy options and the current one', () => {
      expect(findUpgradePolicy().props('checked')).toBe('MINOR');
      expect(findUpgradePolicy().props('options')).toEqual([
        { value: 'PATCH', text: 'Patch versions' },
        { value: 'MINOR', text: 'Minor and patch versions' },
        { value: 'MAJOR', text: 'Major, minor and patch versions' },
      ]);
    });

    it('shows the cooldown, the merge request limit and the maximum updates', () => {
      expect(findCooldown().props('value')).toBe(7);
      expect(findOpenMergeRequests().props('value')).toBe(30);
      expect(findMaxUpdates().props('value')).toBe(10);
    });

    it('bounds the numbers', () => {
      expect(findCooldown().attributes()).toMatchObject({ min: '0', max: '100' });
      expect(findOpenMergeRequests().attributes()).toMatchObject({ min: '0', max: '30' });
      expect(findMaxUpdates().attributes()).toMatchObject({ min: '1', max: '30' });
    });

    it('shows the runner tags as tokens', () => {
      expect(findRunnerTags().props()).toMatchObject({
        value: ['docker', 'linux'],
        ariaLabel: 'Runner tags',
      });
    });

    it('turns batch updates on', () => {
      expect(findBatchUpdates().props('value')).toBe(true);
    });

    describe('when on', () => {
      it('colors the batch updates toggle green', () => {
        expect(findBatchUpdates().attributes('style')).toContain(
          '--gl-toggle-switch-track-color-checked-default: var(--gl-color-green-500)',
        );
      });
    });

    it('has no invalid field', () => {
      expect(findCooldown().props('state')).toBeNull();
      expect(findOpenMergeRequests().props('state')).toBeNull();
      expect(findMaxUpdates().props('state')).toBeNull();
    });
  });

  describe('changes', () => {
    beforeEach(() => {
      createComponent();
    });

    it('emits the upgrade policy', () => {
      findUpgradePolicy().vm.$emit('change', 'MAJOR');

      expect(lastChange()).toEqual({ key: 'upgradePolicy', value: 'MAJOR' });
    });

    it.each`
      field                    | find                             | key
      ${'cooldown'}            | ${() => findCooldown()}          | ${'cooldown'}
      ${'open merge requests'} | ${() => findOpenMergeRequests()} | ${'openMergeRequestsLimit'}
      ${'maximum updates'}     | ${() => findMaxUpdates()}        | ${'maxUpdatesPerBatch'}
    `('emits the number typed in $field', async ({ find, key }) => {
      await find().setValue('12');

      expect(lastChange()).toEqual({ key, value: 12 });
    });

    describe('when a number is cleared', () => {
      beforeEach(async () => {
        await findCooldown().setValue('');
      });

      it('emits an empty string', () => {
        expect(lastChange()).toEqual({ key: 'cooldown', value: '' });
      });
    });

    it('emits the runner tags as a list', () => {
      findRunnerTags().vm.$emit('input', ['docker', 'linux', 'gpu']);

      expect(lastChange()).toEqual({ key: 'runnerTags', value: ['docker', 'linux', 'gpu'] });
    });

    describe('when the last one is removed', () => {
      beforeEach(() => {
        findRunnerTags().vm.$emit('input', []);
      });

      it('emits no tags', () => {
        expect(lastChange()).toEqual({ key: 'runnerTags', value: [] });
      });
    });

    it('emits batch updates', () => {
      findBatchUpdates().vm.$emit('change', false);

      expect(lastChange()).toEqual({ key: 'batchUpdates', value: false });
    });
  });

  describe('maximum updates per batch', () => {
    it('is enabled while batch updates is on', () => {
      createComponent();

      expect(findMaxUpdates().attributes('disabled')).toBeUndefined();
    });

    it('is disabled until batch updates is on', () => {
      createComponent({ overrides: { batchUpdates: false } });

      expect(findMaxUpdates().attributes('disabled')).toBeDefined();
    });

    describe('when batch updates is turned off', () => {
      describe('with an invalid maximum', () => {
        beforeEach(() => {
          createComponent({
            overrides: { maxUpdatesPerBatch: 31 },
            errors: { maxUpdatesPerBatch: 'Enter a whole number from 1 to 30.' },
          });

          findBatchUpdates().vm.$emit('change', false);
        });

        it('resets the maximum to the default', () => {
          expect(wrapper.emitted('change')).toEqual([
            [{ key: 'batchUpdates', value: false }],
            [{ key: 'maxUpdatesPerBatch', value: 10 }],
          ]);
        });
      });

      describe('with a valid maximum', () => {
        beforeEach(() => {
          createComponent();

          findBatchUpdates().vm.$emit('change', false);
        });

        it('keeps the maximum', () => {
          expect(wrapper.emitted('change')).toEqual([[{ key: 'batchUpdates', value: false }]]);
        });
      });
    });
  });

  describe('when the batch updates flag is on', () => {
    it('mentions combined merge requests in the open merge requests help text', () => {
      createComponent();

      expect(wrapper.text()).toContain(
        'A combined merge request from batch updates counts as one.',
      );
    });
  });

  describe('when the batch updates flag is off', () => {
    beforeEach(() => {
      createComponent({ batchUpdatesFlag: false });
    });

    it('hides the batch updates toggle and the maximum updates per batch', () => {
      expect(wrapper.findComponent(GlToggle).exists()).toBe(false);
      expect(findMaxUpdates().exists()).toBe(false);
    });

    it('does not mention batch updates in the open merge requests help text', () => {
      expect(wrapper.text()).not.toContain('combined merge request');
    });

    it('still shows the other fields', () => {
      expect(findCooldown().exists()).toBe(true);
      expect(findOpenMergeRequests().exists()).toBe(true);
    });
  });

  describe('with errors', () => {
    beforeEach(() => {
      createComponent({
        errors: {
          cooldown: 'Enter a whole number of days from 0 to 100.',
          openMergeRequestsLimit: 'Enter a whole number from 0 to 30.',
          maxUpdatesPerBatch: 'Enter a whole number from 1 to 30.',
          runnerTags: 'Remove the duplicate tags.',
        },
      });
    });

    it('outlines the invalid fields', () => {
      expect(findCooldown().props('state')).toBe(false);
      expect(findOpenMergeRequests().props('state')).toBe(false);
      expect(findMaxUpdates().props('state')).toBe(false);
    });

    it('shows each message under its field', () => {
      expect(wrapper.text()).toContain('Enter a whole number of days from 0 to 100.');
      expect(wrapper.text()).toContain('Enter a whole number from 0 to 30.');
      expect(wrapper.text()).toContain('Enter a whole number from 1 to 30.');
      expect(wrapper.text()).toContain('Remove the duplicate tags.');
    });
  });

  describe('when disabled', () => {
    beforeEach(() => {
      createComponent({ disabled: true });
    });

    it('disables every field', () => {
      expect(findUpgradePolicy().props('disabled')).toBe(true);
      expect(findCooldown().attributes('disabled')).toBeDefined();
      expect(findOpenMergeRequests().attributes('disabled')).toBeDefined();
      expect(findRunnerTags().props('disabled')).toBe(true);
      expect(findBatchUpdates().props('disabled')).toBe(true);
      expect(findMaxUpdates().attributes('disabled')).toBeDefined();
    });
  });
});
