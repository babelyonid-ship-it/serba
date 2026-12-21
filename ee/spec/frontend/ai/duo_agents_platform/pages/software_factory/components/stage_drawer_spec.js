import { GlFormCheckbox, GlToggle } from '@gitlab/ui';
import { nextTick } from 'vue';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import StageDrawer from 'ee/ai/duo_agents_platform/pages/software_factory/components/stage_drawer.vue';
import { mockCatalogFlows, validationMessage } from '../mock_data';

const buildStage = {
  name: 'build',
  enabled: true,
  status: 'In dev',
  manual: false,
  checkpoint: false,
  flow: 414,
  markMergeRequestsReady: true,
};

const manualStage = { ...buildStage, manual: true, flow: null, markMergeRequestsReady: false };

const reviewStage = {
  ...buildStage,
  name: 'review',
  checkpoint: true,
  flow: null,
  markMergeRequestsReady: false,
};

describe('StageDrawer', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = mountExtended(StageDrawer, {
      propsData: {
        open: true,
        stage: buildStage,
        nextStage: { name: 'review', enabled: true, status: 'In review' },
        statusNames: ['In dev', 'Done'],
        flows: mockCatalogFlows,
        ...props,
      },
    });
  };

  const findToggle = () => wrapper.findComponent(GlToggle);
  const findStatusListbox = () => wrapper.findComponentByTestId('status-listbox');
  const findFlowListbox = () => wrapper.findComponentByTestId('flow-listbox');
  const findManual = () => wrapper.findByTestId('manual-form-group').findComponent(GlFormCheckbox);
  const findCheckpoint = () =>
    wrapper.findByTestId('checkpoint-form-group').findComponent(GlFormCheckbox);
  const findNextStage = () => wrapper.findByTestId('next-stage');
  const findMarkReadyGroup = () => wrapper.findByTestId('mark-ready-form-group');
  const findMarkReady = () => findMarkReadyGroup().findComponent(GlFormCheckbox);
  const lastStageUpdate = () => wrapper.emitted('update-stage').at(-1)[0];

  describe('a stage that runs a flow', () => {
    beforeEach(() => {
      createComponent();
    });

    it('offers the catalog flows, with the one the file names selected', () => {
      expect(findFlowListbox().props()).toMatchObject({
        selected: 414,
        toggleText: 'Developer flow',
        items: [
          { value: 414, text: 'Developer flow' },
          { value: 415, text: 'Workplan flow' },
          { value: 416, text: 'Custom flow' },
        ],
      });
    });

    describe('when a flow is picked', () => {
      beforeEach(() => {
        findFlowListbox().vm.$emit('select', 415);
      });

      it('emits the catalog item ID', () => {
        expect(lastStageUpdate()).toEqual({ flow: 415 });
      });
    });

    describe('when a status is picked', () => {
      beforeEach(() => {
        findStatusListbox().vm.$emit('select', 'Done');
      });

      it('emits the status', () => {
        expect(lastStageUpdate()).toEqual({ status: 'Done' });
      });
    });

    it('emits mark merge requests ready', () => {
      findMarkReady().vm.$emit('change', false);

      expect(lastStageUpdate()).toEqual({ mark_merge_requests_ready: false });
    });

    it('shows it is not manual, and has no checkpoint', () => {
      expect(findManual().props('checked')).toBe(false);
      expect(findCheckpoint().props('checked')).toBe(false);
      expect(findCheckpoint().props('disabled')).toBe(false);
    });

    it('says where the flow moves the work item', () => {
      expect(findNextStage().text()).toBe('Moves to Review (In review)');
    });

    it('writes a status that contains an apostrophe as the project spelled it', () => {
      createComponent({ nextStage: { name: 'review', enabled: true, status: "Won't do" } });

      expect(findNextStage().text()).toContain("Won't do");
    });

    describe('when the next stage has no status yet', () => {
      beforeEach(() => {
        createComponent({ nextStage: { name: 'review', enabled: true, status: '' } });
      });

      it('names the next stage alone', () => {
        expect(findNextStage().text()).toBe('Moves to Review');
      });
    });

    describe('when no later stage is enabled', () => {
      beforeEach(() => {
        createComponent({ nextStage: null });
      });

      it('says the work item has nowhere to go', () => {
        expect(findNextStage().text()).toContain('No later stage is enabled');
      });
    });

    describe('when it becomes manual', () => {
      beforeEach(() => {
        findManual().vm.$emit('change', true);
      });

      it('drops the settings only a flow uses', () => {
        expect(lastStageUpdate()).toEqual({
          manual: true,
          flow: null,
          checkpoint: null,
          mark_merge_requests_ready: null,
          metadata: null,
        });
      });
    });

    describe('when it gets a checkpoint', () => {
      beforeEach(() => {
        findCheckpoint().vm.$emit('change', true);
      });

      it('drops mark ready', () => {
        expect(lastStageUpdate()).toEqual({ checkpoint: true, mark_merge_requests_ready: null });
      });
    });

    it('disables the stage', () => {
      findToggle().vm.$emit('change', false);

      expect(wrapper.emitted('toggle-enabled')).toEqual([[{ enabled: false }]]);
    });
  });

  describe('the flow the file names', () => {
    it('resolves a foundational flow reference to its catalog item', () => {
      createComponent({ stage: { ...buildStage, flow: 'developer/v1' } });

      expect(findFlowListbox().props()).toMatchObject({
        selected: 414,
        toggleText: 'Developer flow',
      });
    });

    it('resolves an ID the file quotes to its catalog item', () => {
      createComponent({ stage: { ...buildStage, flow: '414' } });

      expect(findFlowListbox().props('selected')).toBe(414);
    });

    it('calls no flow unknown while the catalog is loading', () => {
      createComponent({ flows: [], flowsLoading: true });

      expect(findFlowListbox().props('items')).toEqual([]);
      expect(findFlowListbox().props('toggleText')).not.toContain('414');
    });

    it('writes a flow that contains an ampersand as the file spelled it', () => {
      createComponent({ stage: { ...buildStage, flow: 'a & b' } });

      expect(findFlowListbox().props('toggleText')).toContain('a & b');
    });

    it('keeps a flow that is not in the catalog selected', () => {
      createComponent({ stage: { ...buildStage, flow: 999 } });

      expect(findFlowListbox().props('selected')).toBe(999);
      expect(findFlowListbox().props('toggleText')).toContain('999');
    });
  });

  describe('a stage with a checkpoint', () => {
    beforeEach(() => {
      createComponent({
        stage: { ...buildStage, checkpoint: true, markMergeRequestsReady: false },
      });
    });

    it('does not say where the work item moves, and has no mark ready field', () => {
      expect(findNextStage().exists()).toBe(false);
      expect(findMarkReadyGroup().exists()).toBe(false);
    });

    describe('when the checkpoint is removed', () => {
      beforeEach(() => {
        findCheckpoint().vm.$emit('change', false);
      });

      it('removes it from the file', () => {
        expect(lastStageUpdate()).toEqual({ checkpoint: null });
      });
    });
  });

  describe('a manual stage', () => {
    beforeEach(() => {
      createComponent({ stage: manualStage });
    });

    it('shows it is manual', () => {
      expect(findManual().props('checked')).toBe(true);
    });

    it('has no flow, checkpoint or mark ready field, and does not say where it moves', () => {
      expect(findFlowListbox().exists()).toBe(false);
      expect(wrapper.findByTestId('checkpoint-form-group').exists()).toBe(false);
      expect(findMarkReadyGroup().exists()).toBe(false);
      expect(findNextStage().exists()).toBe(false);
    });

    describe('when it stops being manual', () => {
      beforeEach(() => {
        findManual().vm.$emit('change', false);
      });

      it('takes the default flow of the stage', () => {
        expect(lastStageUpdate()).toEqual({ manual: null, flow: 414 });
      });
    });
  });

  describe('a stage that is not enabled', () => {
    beforeEach(() => {
      createComponent({ stage: { name: 'build', enabled: false } });
    });

    it('shows nothing but the toggle', () => {
      expect(findToggle().props('value')).toBe(false);
      expect(findStatusListbox().exists()).toBe(false);
      expect(wrapper.findByTestId('manual-form-group').exists()).toBe(false);
    });

    describe('when enabled', () => {
      beforeEach(() => {
        findToggle().vm.$emit('change', true);
      });

      it('runs its default flow and marks merge requests ready', () => {
        expect(wrapper.emitted('toggle-enabled')).toEqual([
          [{ enabled: true, settings: { mark_merge_requests_ready: true, flow: 414 } }],
        ]);
      });
    });
  });

  describe.each`
    name        | settings
    ${'triage'} | ${{}}
    ${'plan'}   | ${{ flow: 415 }}
    ${'verify'} | ${{ manual: true }}
    ${'review'} | ${{ flow: 414 }}
    ${'ship'}   | ${{ manual: true }}
  `('enabling $name', ({ name, settings }) => {
    beforeEach(() => {
      createComponent({ stage: { name, enabled: false } });
      findToggle().vm.$emit('change', true);
    });

    it('sends its default settings', () => {
      expect(wrapper.emitted('toggle-enabled')).toEqual([[{ enabled: true, settings }]]);
    });
  });

  describe('statuses', () => {
    beforeEach(() => {
      createComponent({
        statusNames: ['Start', 'In dev', 'Done'],
        usedStatuses: { start: 'Triage' },
        canCreateStatus: true,
      });
    });

    it('leaves out the statuses other stages use', () => {
      expect(findStatusListbox().props('items')).toEqual([
        { value: 'In dev', text: 'In dev' },
        { value: 'Done', text: 'Done' },
      ]);
    });

    it('filters by the search term', async () => {
      findStatusListbox().vm.$emit('search', 'do');
      await nextTick();

      expect(findStatusListbox().props('items')).toEqual([{ value: 'Done', text: 'Done' }]);
    });

    describe('when the drawer moves to another stage', () => {
      beforeEach(async () => {
        findStatusListbox().vm.$emit('search', 'do');
        await wrapper.setProps({ stage: { ...buildStage, name: 'plan' } });
      });

      it('forgets the search term', () => {
        expect(findStatusListbox().props('items')).toHaveLength(2);
      });
    });

    it('emits create-status with the search term', async () => {
      findStatusListbox().vm.$emit('search', ' Verification ');
      await nextTick();
      wrapper.findComponentByTestId('create-status-button').vm.$emit('click');

      expect(wrapper.emitted('create-status')).toEqual([['Verification']]);
    });
  });

  describe('the review stage', () => {
    beforeEach(() => {
      createComponent({ stage: reviewStage });
    });

    it('shows its checkpoint as fixed, with the reason', () => {
      expect(findCheckpoint().props()).toMatchObject({ checked: true, disabled: true });
      expect(wrapper.findByTestId('checkpoint-form-group').text()).toContain('a person merges');
    });

    it('does not say where the work item moves, and has no mark ready field', () => {
      expect(findNextStage().exists()).toBe(false);
      expect(findMarkReadyGroup().exists()).toBe(false);
    });

    describe('when the file turns its checkpoint off', () => {
      beforeEach(() => {
        createComponent({ stage: { ...reviewStage, checkpoint: false } });
        findCheckpoint().vm.$emit('change', true);
      });

      it('lets the author turn it back on, by removing the setting and mark ready', () => {
        expect(lastStageUpdate()).toEqual({ checkpoint: null, mark_merge_requests_ready: null });
      });
    });
  });

  describe('validation messages', () => {
    it('shows an error on the field it is about, and marks the field invalid', () => {
      createComponent({
        errors: [validationMessage('stages.build.flow', 'The flow is not a flow.')],
      });

      expect(wrapper.findByTestId('flow-form-group').text()).toContain('The flow is not a flow.');
      expect(wrapper.findByTestId('flow-form-group').classes()).toContain('is-invalid');
    });

    // GlFormGroup's state does not reach a listbox toggle, so the toggle is marked separately.
    it('marks the flow listbox itself as invalid, not just the group around it', () => {
      createComponent({
        errors: [validationMessage('stages.build.flow', 'The flow is not a flow.')],
      });

      expect(findFlowListbox().props('toggleClass')).toBe('!gl-shadow-inner-1-red-400');
    });

    describe('when there is no error', () => {
      beforeEach(() => {
        createComponent();
      });

      it('leaves the flow listbox unmarked', () => {
        expect(findFlowListbox().props('toggleClass')).toBeNull();
      });
    });

    it('shows a warning on the field it is about, without marking the field invalid', () => {
      createComponent({
        warnings: [
          validationMessage('stages.build.flow', 'The flow is not enabled.', 'flow_not_enabled'),
        ],
      });

      expect(wrapper.findByTestId('flow-warning').text()).toBe('The flow is not enabled.');
      expect(wrapper.findByTestId('flow-form-group').classes()).not.toContain('is-invalid');
    });

    // The status takes its path from `statusMessagePath`, not `stageMessagePath` like the rest.
    it('shows a warning about the status beside the status', () => {
      createComponent({
        warnings: [validationMessage('status.build', 'The status is odd.', 'unknown_key')],
      });

      expect(wrapper.findByTestId('status-warning').text()).toBe('The status is odd.');
      expect(wrapper.findByTestId('status-form-group').classes()).not.toContain('is-invalid');
    });

    it.each`
      field           | path                         | testId
      ${'manual'}     | ${'stages.build.manual'}     | ${'manual-form-group'}
      ${'checkpoint'} | ${'stages.build.checkpoint'} | ${'checkpoint-form-group'}
    `('shows an error about $field under it, not at the top', ({ path, testId }) => {
      createComponent({ errors: [validationMessage(path, 'The setting is wrong.')] });

      expect(wrapper.findByTestId(testId).text()).toContain('The setting is wrong.');
      expect(wrapper.findByTestId(testId).classes()).toContain('is-invalid');
      expect(wrapper.findByTestId('stage-drawer-errors').exists()).toBe(false);
    });

    it.each`
      field           | path                         | testId
      ${'manual'}     | ${'stages.build.manual'}     | ${'manual-warning'}
      ${'checkpoint'} | ${'stages.build.checkpoint'} | ${'checkpoint-warning'}
    `('shows a warning about $field beside it', ({ path, testId }) => {
      createComponent({ warnings: [validationMessage(path, 'Chaining is off.', 'chaining_off')] });

      expect(wrapper.findByTestId(testId).text()).toBe('Chaining is off.');
      expect(wrapper.findByTestId('stage-drawer-warnings').exists()).toBe(false);
    });

    it('shows an error about the checkpoint of a manual stage under Manual', () => {
      createComponent({
        stage: { ...manualStage, checkpoint: true },
        errors: [validationMessage('stages.build.checkpoint', 'No checkpoint on a manual stage.')],
      });

      expect(wrapper.findByTestId('manual-form-group').text()).toContain(
        'No checkpoint on a manual stage.',
      );
      expect(wrapper.findByTestId('stage-drawer-errors').exists()).toBe(false);
    });

    it('collects messages that belong to no field at the top', () => {
      createComponent({
        errors: [validationMessage('stages.build', 'The stage is wrong.')],
        warnings: [validationMessage('stages.build.nope', 'nope is ignored.', 'unknown_key')],
      });

      expect(wrapper.findByTestId('stage-drawer-errors').text()).toContain('The stage is wrong.');
      expect(wrapper.findByTestId('stage-drawer-warnings').text()).toContain('nope is ignored.');
    });

    it('collects messages about a field it is not showing at the top', () => {
      createComponent({
        stage: { ...manualStage, flow: 414 },
        errors: [validationMessage('stages.build.flow', 'No flow on a manual stage.')],
      });

      expect(wrapper.findByTestId('stage-drawer-errors').text()).toContain(
        'No flow on a manual stage.',
      );
    });
  });
});
