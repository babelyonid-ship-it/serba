import { GlFormGroup, GlFormInput } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import DefaultStageFields from 'ee/analytics/cycle_analytics/vsa_settings/components/default_stage_fields.vue';
import { customStageEvents as stageEvents } from '../../mock_data';

let wrapper = null;

const defaultStageIndex = 0;
const totalStages = 5;
const stageNameError = 'Name is required';
const defaultErrors = { name: [stageNameError] };
const ISSUE_CREATED = { id: 'issue_created', name: 'Issue created' };
const ISSUE_CLOSED = { id: 'issue_closed', name: 'Issue closed' };
const defaultStage = {
  name: 'Cool new stage',
  startEventIdentifier: ISSUE_CREATED.id,
  endEventIdentifier: ISSUE_CLOSED.id,
  endEventLabel: 'some_label',
};

describe('DefaultStageFields', () => {
  function createComponent({ stage = defaultStage, errors = {} } = {}) {
    return shallowMountExtended(DefaultStageFields, {
      provide: { stageEvents },
      propsData: {
        index: defaultStageIndex,
        totalStages,
        stage,
        errors,
        stageLabel: 'Stage 1',
      },
      stubs: {
        'labels-selector': false,
      },
    });
  }

  const findStageFieldName = () => wrapper.findComponent('[name="create-value-stream-stage-0"]');
  const findStageFieldNameInput = () => findStageFieldName().findComponent(GlFormInput);
  const findStartEvent = () => wrapper.findByTestId('stage-start-event-0');
  const findEndEvent = () => wrapper.findByTestId('stage-end-event-0');
  const findFormGroup = () => wrapper.findComponent(GlFormGroup);
  // `stage_field_move.vue` and `stage_field_actions.vue` share the component name `StageFieldActions`, so find them by stub tag.
  const findFieldActions = () => wrapper.findComponent('stage-field-actions-stub');
  const findFieldMove = () => wrapper.findComponent('stage-field-move-stub');

  beforeEach(() => {
    wrapper = createComponent();
  });

  it('renders the stage field name', () => {
    expect(findStageFieldNameInput().exists()).toBe(true);
    expect(findStageFieldNameInput().html()).toContain(defaultStage.name);
  });

  it('disables input for the stage field name', () => {
    expect(findStageFieldNameInput().attributes('disabled')).toBeDefined();
  });

  it('renders the field start event', () => {
    expect(findStartEvent().text()).toContain(ISSUE_CREATED.name);
  });

  it('renders the field end event', () => {
    expect(findEndEvent().text()).toContain(ISSUE_CLOSED.name);
  });

  it('does not emits any input', () => {
    expect(wrapper.emitted('input')).toBeUndefined();

    const newInput = 'coooool';
    findStageFieldName().vm.$emit('input', newInput);
    expect(wrapper.emitted('input')).toBeUndefined();
  });

  describe('StageFieldActions', () => {
    describe('when the stage is hidden', () => {
      it('emits a `hide` event', () => {
        expect(wrapper.emitted('hide')).toBeUndefined();

        findFieldActions().vm.$emit('hide', defaultStageIndex);
        expect(wrapper.emitted('hide')[0]).toEqual([defaultStageIndex]);
      });
    });

    describe('when the stage is moved', () => {
      it('emits a `move` event', () => {
        expect(wrapper.emitted('move')).toBeUndefined();

        findFieldMove().vm.$emit('move', defaultStageIndex);
        expect(wrapper.emitted('move')[0]).toEqual([defaultStageIndex]);
      });
    });
  });

  describe('with field errors', () => {
    beforeEach(() => {
      wrapper = createComponent({ errors: defaultErrors });
    });

    it('displays the field error', () => {
      expect(findFormGroup().props('invalidFeedback')).toBe(stageNameError);
    });
  });
});
