import { nextTick } from 'vue';
import { GlBadge, GlDisclosureDropdown, GlLink, GlSprintf } from '@gitlab/ui';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import FlowTriggerConditions from 'ee/ai/duo_agents_platform/pages/flow_triggers/components/flow_trigger_conditions.vue';
import FlowTriggerConditionForm from 'ee/ai/duo_agents_platform/pages/flow_triggers/components/flow_trigger_condition_form.vue';
import FlowTriggerConditionRow from 'ee/ai/duo_agents_platform/pages/flow_triggers/components/flow_trigger_condition_row.vue';

describe('FlowTriggerConditions', () => {
  let wrapper;

  const pipelineFilter = {
    pipeline_hooks: {
      rules: [{ field: 'object_attributes.status', operator: 'in', value: ['failed'] }],
    },
  };

  const createWrapper = ({ props = {}, provide = {}, stubs = {}, attachTo } = {}) => {
    wrapper = shallowMountExtended(FlowTriggerConditions, {
      propsData: { itemTypeLabel: 'flow', ...props },
      provide: { glFeatures: {}, isGroupNamespace: false, ...provide },
      stubs: { CrudComponent, ...stubs },
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
      attachTo,
    });
  };

  const findRows = () => wrapper.findAllComponents(FlowTriggerConditionRow);
  const findForm = () => wrapper.findComponent(FlowTriggerConditionForm);
  const findAddDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findAddItems = () => findAddDropdown().props('items');
  // The dropdown renders items as data, so adding is driven through the item's action.
  const triggerAddEvent = () => {
    findAddItems()
      .find(({ text }) => text === 'On an event')
      .action();
    return nextTick();
  };
  const findEmpty = () => wrapper.findByTestId('crud-empty');
  const findScheduleDisabledHint = () => wrapper.findByTestId('schedule-disabled-hint');
  const findSettingsLink = () => findScheduleDisabledHint().findComponent(GlLink);
  const findError = () => wrapper.findByTestId('conditions-error');

  const lastEmitted = (event) => {
    const emissions = wrapper.emitted(event);
    return emissions[emissions.length - 1][0];
  };

  describe('when nothing is configured', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('renders an empty state that offers only an event', () => {
      expect(findEmpty().text()).toBe('No conditions yet. Add an event.');
    });

    it('reports the list as invalid', () => {
      expect(lastEmitted('update:filter-valid')).toBe(false);
    });

    it('does not show an error until errors are requested', () => {
      expect(findError().exists()).toBe(false);
    });
  });

  describe('when errors are shown and nothing is configured', () => {
    beforeEach(() => {
      createWrapper({ props: { showErrors: true } });
    });

    it('explains that a condition is required', () => {
      expect(findError().text()).toBe('Add a condition so this flow knows when to run.');
    });
  });

  describe('when conditions are configured', () => {
    beforeEach(() => {
      createWrapper({
        props: { eventTypes: ['mention', 'pipeline_hooks'], filter: pipelineFilter },
      });
    });

    it('renders a row per configured condition', () => {
      expect(findRows()).toHaveLength(2);
      expect(findRows().at(0).props('typeValue')).toBe('mention');
      expect(findRows().at(1).props('typeValue')).toBe('pipeline_hooks');
    });

    it('reports the list as valid', () => {
      expect(lastEmitted('update:filter-valid')).toBe(true);
    });
  });

  describe('when a configured event type is missing its configuration', () => {
    beforeEach(() => {
      createWrapper({ props: { eventTypes: ['pipeline_hooks'], showErrors: true } });
    });

    it('reports the list as invalid', () => {
      expect(lastEmitted('update:filter-valid')).toBe(false);
    });

    it('surfaces the error on the row', () => {
      expect(findRows().at(0).props('invalidFeedback')).toBe('Select at least one pipeline event.');
    });
  });

  describe('when unknown event types are stored', () => {
    const findUnknownConditions = () => wrapper.findAllByTestId('unknown-condition');

    describe('next to a known event type', () => {
      beforeEach(() => {
        createWrapper({ props: { eventTypes: ['mention'], unknownEventTypes: [11] } });
      });

      it('shows them read-only after the known rows', () => {
        expect(findRows()).toHaveLength(1);
        expect(findUnknownConditions()).toHaveLength(1);
        expect(findUnknownConditions().at(0).text()).toContain('Unknown event (11)');
        expect(findUnknownConditions().at(0).find('button').exists()).toBe(false);
      });

      it('counts them as conditions', () => {
        expect(wrapper.findComponent(CrudComponent).props('count')).toBe(2);
      });
    });

    describe('as the only condition', () => {
      beforeEach(() => {
        createWrapper({ props: { unknownEventTypes: [11], showErrors: true } });
      });

      it('reports the list as valid', () => {
        expect(lastEmitted('update:filter-valid')).toBe(true);
      });

      it('does not ask for a condition', () => {
        expect(findEmpty().exists()).toBe(false);
        expect(findError().exists()).toBe(false);
      });
    });
  });

  describe('when the flow is Duo Developer', () => {
    beforeEach(async () => {
      createWrapper({ props: { foundationalFlowReference: 'developer/v1' } });
      await triggerAddEvent();
    });

    it('passes the flow to the condition form', () => {
      expect(findForm().props('foundationalFlowReference')).toBe('developer/v1');
    });
  });

  describe('adding a condition', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('does not render the form until something is being added', () => {
      expect(findForm().exists()).toBe(false);
    });

    // The schedule event type is gated off until the backend lands, so only the event
    // choice is offered for now.
    it('offers a choice per catalyst', () => {
      expect(findAddItems().map(({ text }) => text)).toEqual(['On an event']);
    });

    it('opens an event form', async () => {
      await triggerAddEvent();

      expect(findForm().props()).toMatchObject({
        mode: 'event',
        typeValue: null,
        isNew: true,
        foundationalFlowReference: null,
      });
    });

    it('appends the saved condition', async () => {
      await triggerAddEvent();
      await findForm().vm.$emit('save', {
        typeValue: 'pipeline_hooks',
        filter: pipelineFilter,
      });

      expect(lastEmitted('update:event-types')).toEqual(['pipeline_hooks']);
      expect(lastEmitted('update:filter')).toEqual(pipelineFilter);
    });

    it('closes the form on cancel', async () => {
      await triggerAddEvent();
      await findForm().vm.$emit('cancel');

      expect(findForm().exists()).toBe(false);
    });

    describe('when schedules are enabled', () => {
      const glFeatures = { aiFlowSchedules: true, autonomousServiceAccountExecution: true };

      describe('when the namespace is a group', () => {
        beforeEach(() => {
          createWrapper({
            provide: { glFeatures, isGroupNamespace: true },
            props: { scheduleSupported: true },
          });
        });

        it('lists the schedule as disabled', () => {
          expect(findAddItems().map(({ text, disabled }) => ({ text, disabled }))).toEqual([
            { text: 'On a schedule', disabled: true },
            { text: 'On an event', disabled: undefined },
          ]);
          expect(findAddItems()[0].extraAttrs).toEqual({ class: '!gl-cursor-not-allowed' });
          expect(findAddItems()[0].tooltip).toBe(
            "Schedules aren't available for group triggers. To run on a schedule, enable this directly in a project.",
          );
        });

        it('does not start a schedule from the disabled choice', async () => {
          findAddItems()[0].action();
          await nextTick();

          expect(findForm().exists()).toBe(false);
        });

        it('omits the schedule from the empty state and description', () => {
          expect(findEmpty().text()).toBe('No conditions yet. Add an event.');
          expect(wrapper.findComponent(CrudComponent).props('description')).toBe(
            'Run when something happens in the project. You can have multiple conditions.',
          );
        });
      });

      describe('when the flow cannot be scheduled', () => {
        beforeEach(() => {
          createWrapper({ provide: { glFeatures }, props: { scheduleSupported: false } });
        });

        it('does not offer a schedule', () => {
          expect(findAddItems().map(({ text }) => text)).toEqual(['On an event']);
        });

        it('omits the schedule from the empty state and description', () => {
          expect(findEmpty().text()).toBe('No conditions yet. Add an event.');
          expect(wrapper.findComponent(CrudComponent).props('description')).toBe(
            'Run when something happens in the project. You can have multiple conditions.',
          );
        });
      });

      describe('when scheduled automations are turned off', () => {
        beforeEach(() => {
          createWrapper({
            provide: { glFeatures, duoSettings: { duoScheduledTriggersEnabled: false } },
            props: { scheduleSupported: true },
          });
        });

        it('does not offer a schedule', () => {
          expect(findAddItems().map(({ text }) => text)).toEqual(['On an event']);
        });
      });

      describe('when experiment and beta features are turned off', () => {
        beforeEach(() => {
          createWrapper({
            provide: { glFeatures, duoSettings: { duoBetaFeaturesEnabled: false } },
            props: { scheduleSupported: true },
          });
        });

        it('does not offer a schedule', () => {
          expect(findAddItems().map(({ text }) => text)).toEqual(['On an event']);
        });
      });

      describe('when the user cannot turn scheduled automations back on', () => {
        beforeEach(() => {
          createWrapper({
            provide: { glFeatures, duoSettings: { duoScheduledTriggersEnabled: false } },
            props: { scheduleSupported: true },
            stubs: { GlSprintf },
          });
        });

        it('names who can turn the setting back on', () => {
          expect(findScheduleDisabledHint().text()).toMatchInterpolatedText(
            'Scheduled automations are turned off for this project. Ask a group Owner or administrator to turn them back on.',
          );
          expect(findSettingsLink().exists()).toBe(false);
        });
      });

      describe('when scheduled automations can be turned on in the project settings', () => {
        beforeEach(() => {
          createWrapper({
            provide: {
              glFeatures,
              duoSettings: {
                duoScheduledTriggersEnabled: false,
                duoScheduledTriggersSettingsPath:
                  '/my-group/my-project/edit#js-gitlab-duo-settings',
                duoSettingsPath: '/groups/foo/-/duo',
              },
            },
            props: { scheduleSupported: true },
            stubs: { GlSprintf },
          });
        });

        it('links to the project settings', () => {
          expect(findSettingsLink().attributes('href')).toBe(
            '/my-group/my-project/edit#js-gitlab-duo-settings',
          );
        });
      });

      describe('when the user can turn scheduled automations on in GitLab Duo settings', () => {
        beforeEach(() => {
          createWrapper({
            provide: {
              glFeatures,
              duoSettings: {
                duoScheduledTriggersEnabled: false,
                duoSettingsPath: '/groups/foo/-/duo',
              },
            },
            props: { scheduleSupported: true },
            stubs: { GlSprintf },
          });
        });

        it('links to GitLab Duo settings', () => {
          expect(findScheduleDisabledHint().text()).toMatchInterpolatedText(
            'Scheduled automations are turned off for this project. Turn them on in GitLab Duo settings.',
          );
          expect(findSettingsLink().attributes('href')).toBe('/groups/foo/-/duo');
        });
      });

      describe.each`
        reason                    | provideOverride                                                                           | propsOverride
        ${'a group'}              | ${{ isGroupNamespace: true }}                                                             | ${{ scheduleSupported: true }}
        ${'the flow target'}      | ${{}}                                                                                     | ${{ scheduleSupported: false }}
        ${'both flags being off'} | ${{ glFeatures: {} }}                                                                     | ${{ scheduleSupported: true }}
        ${'a partial rollout'}    | ${{ glFeatures: { aiFlowSchedules: true } }}                                              | ${{ scheduleSupported: true }}
        ${'beta being off'}       | ${{ duoSettings: { duoScheduledTriggersEnabled: false, duoBetaFeaturesEnabled: false } }} | ${{ scheduleSupported: true }}
      `('when $reason hides the schedule option instead', ({ provideOverride, propsOverride }) => {
        beforeEach(() => {
          createWrapper({
            provide: {
              glFeatures,
              duoSettings: { duoScheduledTriggersEnabled: false },
              ...provideOverride,
            },
            props: propsOverride,
          });
        });

        it('stays silent', () => {
          expect(findScheduleDisabledHint().exists()).toBe(false);
        });
      });

      describe('when beta and the owner setting are both off', () => {
        beforeEach(() => {
          createWrapper({
            provide: {
              glFeatures,
              duoSettings: { duoScheduledTriggersEnabled: false, duoBetaFeaturesEnabled: false },
            },
            props: { scheduleSupported: true },
          });
        });

        it('hides the schedule option entirely, not just the disabled hint', () => {
          expect(findScheduleDisabledHint().exists()).toBe(false);
          expect(findAddItems().map(({ text }) => text)).toEqual(['On an event']);
        });
      });

      it('says why the schedule option is missing in the compact modal too', () => {
        createWrapper({
          provide: { glFeatures, duoSettings: { duoScheduledTriggersEnabled: false } },
          props: { scheduleSupported: true, compact: true },
        });

        expect(findScheduleDisabledHint().exists()).toBe(true);
      });

      describe('when the scheduled automations setting was never provided', () => {
        beforeEach(() => {
          createWrapper({
            provide: { glFeatures, duoSettings: {} },
            props: { scheduleSupported: true },
          });
        });

        it('still offers a schedule', () => {
          expect(findAddItems().map(({ text }) => text)).toEqual(['On a schedule', 'On an event']);
        });
      });

      describe('when a schedule can be added', () => {
        beforeEach(() => {
          createWrapper({ provide: { glFeatures }, props: { scheduleSupported: true } });
        });

        it('offers a schedule and an event', () => {
          expect(findAddItems().map(({ text }) => text)).toEqual(['On a schedule', 'On an event']);
        });

        it('names a schedule in the empty state and description', () => {
          expect(findEmpty().text()).toBe('No conditions yet. Add a schedule or an event.');
          expect(wrapper.findComponent(CrudComponent).props('description')).toBe(
            'Run at set times, or when something happens in the project. You can have multiple conditions.',
          );
        });
      });

      it('marks only the schedule choice as beta', () => {
        createWrapper({
          provide: { glFeatures },
          props: { scheduleSupported: true },
          stubs: {
            GlDisclosureDropdown: {
              props: ['items'],
              template: `<ul><li v-for="item in items" :key="item.text" data-testid="add-item">
                <slot name="list-item" :item="item" /></li></ul>`,
            },
          },
        });
        const items = wrapper.findAllByTestId('add-item').wrappers;

        expect(items.map((item) => item.findComponent(GlBadge).exists())).toEqual([true, false]);
      });

      describe.each`
        isGroupNamespace | scheduleTooltip
        ${false}         | ${undefined}
        ${true}          | ${"Schedules aren't available for group triggers. To run on a schedule, enable this directly in a project."}
      `(
        'tooltips when isGroupNamespace is $isGroupNamespace',
        ({ isGroupNamespace, scheduleTooltip }) => {
          const createItemsWrapper = () =>
            createWrapper({
              provide: { glFeatures, isGroupNamespace },
              props: { scheduleSupported: true },
              stubs: {
                GlDisclosureDropdown: {
                  props: ['items'],
                  template: `<ul><li v-for="item in items" :key="item.text" data-testid="add-item">
                  <slot name="list-item" :item="item" /></li></ul>`,
                },
              },
            });

          it('binds the tooltip only to the disabled schedule choice', () => {
            createItemsWrapper();
            const tooltips = wrapper
              .findAllByTestId('add-item')
              .wrappers.map(
                (item) => getBinding(item.element.firstElementChild, 'gl-tooltip').value,
              );

            expect(tooltips).toEqual([scheduleTooltip, undefined]);
          });

          it('renders the tooltip text for screen readers only on the disabled schedule choice', () => {
            createItemsWrapper();
            const reasons = wrapper.findAllByTestId('add-item-sr-reason').wrappers;

            expect(reasons.map((reason) => reason.text())).toEqual(
              isGroupNamespace ? [scheduleTooltip] : [],
            );
            expect(reasons.every((reason) => reason.classes('gl-sr-only'))).toBe(true);
          });
        },
      );
    });
  });

  describe('while a condition form is open', () => {
    beforeEach(async () => {
      createWrapper({ props: { eventTypes: ['mention'], showErrors: true } });
      await triggerAddEvent();
    });

    it('reports the list as invalid, so the trigger cannot be saved mid-edit', () => {
      expect(lastEmitted('update:filter-valid')).toBe(false);
    });

    it('says what to do about it', () => {
      expect(findError().text()).toBe('Finish or cancel the open condition before saving.');
    });

    it('becomes valid again once the form is closed', async () => {
      await findForm().vm.$emit('cancel');

      expect(lastEmitted('update:filter-valid')).toBe(true);
      expect(findError().exists()).toBe(false);
    });
  });

  describe('event types already in the list', () => {
    beforeEach(async () => {
      createWrapper({ props: { eventTypes: ['mention'] } });
      await triggerAddEvent();
    });

    it('are not selectable again', () => {
      const values = findForm()
        .props('typeOptions')
        .map(({ value }) => value);

      expect(values).not.toContain('mention');
    });
  });

  describe('the merge request event description', () => {
    describe.each`
      dapSoftwareFactory | description
      ${false}           | ${'Trigger flow when a merge request is created, ready, approved, merged, or has conflicts.'}
      ${true}            | ${'Trigger flow when a merge request is created, ready, approved, merged, has changes requested, or has conflicts.'}
    `('when dapSoftwareFactory is $dapSoftwareFactory', ({ dapSoftwareFactory, description }) => {
      beforeEach(async () => {
        createWrapper({
          provide: { glFeatures: { dapSoftwareFactory } },
        });
        await triggerAddEvent();
      });

      it(`is "${description}"`, () => {
        const option = findForm()
          .props('typeOptions')
          .find(({ value }) => value === 'merge_request');

        expect(option.description).toBe(description);
      });
    });
  });

  describe('editing a condition', () => {
    beforeEach(async () => {
      createWrapper({
        props: { eventTypes: ['mention', 'pipeline_hooks'], filter: pipelineFilter },
      });
      await findRows().at(1).vm.$emit('edit');
    });

    it('opens the form with the existing configuration', () => {
      expect(findForm().props()).toMatchObject({
        mode: 'event',
        typeValue: 'pipeline_hooks',
        filter: pipelineFilter,
        isNew: false,
      });
    });

    it('marks only the edited row, so the list shows what the form is working on', () => {
      expect(findRows().at(0).props('isEditing')).toBe(false);
      expect(findRows().at(1).props('isEditing')).toBe(true);
    });

    it('unmarks the row once the form closes', async () => {
      await findForm().vm.$emit('cancel');

      expect(findRows().at(1).props('isEditing')).toBe(false);
    });

    it('keeps the edited event type selectable', () => {
      const values = findForm()
        .props('typeOptions')
        .map(({ value }) => value);

      expect(values).toContain('pipeline_hooks');
    });

    it('replaces the condition in place', async () => {
      await findForm().vm.$emit('save', { typeValue: 'work_item', filter: {} });

      expect(lastEmitted('update:event-types')).toEqual(['mention', 'work_item']);
    });

    it('drops the configuration of the event type it replaced', async () => {
      await findForm().vm.$emit('save', { typeValue: 'work_item', filter: {} });

      expect(lastEmitted('update:filter')).toEqual({});
    });
  });

  // The row that opened the form is disabled straight afterwards, so focus cannot be left
  // behind on it. Needs the real form, whose container carries the tabindex, attached to the
  // document so it can actually take focus.
  describe('focus handling', () => {
    const createAttachedWrapper = () =>
      createWrapper({
        props: { eventTypes: ['mention'] },
        stubs: { FlowTriggerConditionForm },
        attachTo: document.body,
      });

    describe('when a condition is opened for editing', () => {
      beforeEach(async () => {
        createAttachedWrapper();
        await findRows().at(0).vm.$emit('edit');
        await nextTick();
      });

      it('moves focus into the form', () => {
        expect(findForm().element).toBe(document.activeElement);
      });
    });

    describe('when a condition is added', () => {
      beforeEach(async () => {
        createAttachedWrapper();
        await triggerAddEvent();
        await nextTick();
      });

      it('moves focus into the form', () => {
        expect(findForm().element).toBe(document.activeElement);
      });
    });
  });

  describe('removing a condition', () => {
    beforeEach(async () => {
      createWrapper({
        props: { eventTypes: ['mention', 'pipeline_hooks'], filter: pipelineFilter },
      });
      await findRows().at(1).vm.$emit('remove');
    });

    it('drops the event type', () => {
      expect(lastEmitted('update:event-types')).toEqual(['mention']);
    });

    it('drops its configuration', () => {
      expect(lastEmitted('update:filter')).toEqual({});
    });
  });

  describe('when the condition being edited is removed', () => {
    beforeEach(async () => {
      createWrapper({ props: { eventTypes: ['mention'] } });
      await findRows().at(0).vm.$emit('edit');
      await findRows().at(0).vm.$emit('remove');
    });

    it('closes the form', () => {
      expect(findForm().exists()).toBe(false);
    });
  });

  describe('goals', () => {
    const goals = { mention: 'Summarize the thread.' };

    it('passes the goal for the condition being edited into the form', async () => {
      createWrapper({
        props: { eventTypes: ['mention'], goals, goalSupported: true, goalHelpVisible: true },
      });
      await findRows().at(0).vm.$emit('edit');

      expect(findForm().props()).toMatchObject({
        goal: 'Summarize the thread.',
        goalSupported: true,
        goalHelpVisible: true,
      });
    });

    describe('when the condition has no goal', () => {
      beforeEach(async () => {
        createWrapper({ props: { eventTypes: ['mention'], goalSupported: true } });
        await findRows().at(0).vm.$emit('edit');
      });

      it('passes an empty goal', () => {
        expect(findForm().props('goal')).toBe('');
      });
    });

    it('stores the goal the form saves', async () => {
      createWrapper({ props: { eventTypes: ['mention'], goals, goalSupported: true } });
      await findRows().at(0).vm.$emit('edit');

      await findForm().vm.$emit('save', {
        typeValue: 'mention',
        filter: {},
        goal: 'Reply in three bullets.',
      });

      expect(lastEmitted('update:goals')).toEqual({ mention: 'Reply in three bullets.' });
    });

    describe('when the goal is cleared', () => {
      beforeEach(async () => {
        createWrapper({ props: { eventTypes: ['mention'], goals, goalSupported: true } });
        await findRows().at(0).vm.$emit('edit');
        await findForm().vm.$emit('save', { typeValue: 'mention', filter: {}, goal: '' });
      });

      // The model rejects an empty goal, so the key goes rather than holding ''.
      it('drops the key', () => {
        expect(lastEmitted('update:goals')).toEqual({});
      });
    });

    describe('when the condition changes event type', () => {
      beforeEach(async () => {
        createWrapper({ props: { eventTypes: ['mention'], goals, goalSupported: true } });
        await findRows().at(0).vm.$emit('edit');
        await findForm().vm.$emit('save', {
          typeValue: 'pipeline_hooks',
          filter: {},
          goal: 'Summarize the thread.',
        });
      });

      it('moves the goal', () => {
        expect(lastEmitted('update:goals')).toEqual({ pipeline_hooks: 'Summarize the thread.' });
      });
    });

    it('shows the goal on the collapsed row', () => {
      createWrapper({ props: { eventTypes: ['mention'], goals, goalSupported: true } });

      expect(findRows().at(0).props('goal')).toBe('Summarize the thread.');
    });

    it('passes an empty goal to a row that has none', () => {
      createWrapper({ props: { eventTypes: ['mention'], goalSupported: true } });

      expect(findRows().at(0).props('goal')).toBe('');
    });

    describe('when the condition is removed', () => {
      beforeEach(async () => {
        createWrapper({ props: { eventTypes: ['mention'], goals, goalSupported: true } });
        await findRows().at(0).vm.$emit('remove');
      });

      it('drops the goal', () => {
        expect(lastEmitted('update:goals')).toEqual({});
      });
    });

    // An edit must not erase a goal the author cannot see.
    describe('when the flow accepts no goal', () => {
      it('keeps the stored goal through an edit', async () => {
        createWrapper({ props: { eventTypes: ['mention'], goals, goalSupported: false } });
        await findRows().at(0).vm.$emit('edit');

        await findForm().vm.$emit('save', { typeValue: 'mention', filter: {}, goal: '' });

        expect(lastEmitted('update:goals')).toEqual({ mention: 'Summarize the thread.' });
      });

      describe('when the event type changes', () => {
        beforeEach(async () => {
          createWrapper({ props: { eventTypes: ['mention'], goals, goalSupported: false } });
          await findRows().at(0).vm.$emit('edit');
          await findForm().vm.$emit('save', { typeValue: 'pipeline_hooks', filter: {}, goal: '' });
        });

        // Moving it would add a goal the author cannot see under a new event type.
        it('drops the stored goal', () => {
          expect(lastEmitted('update:goals')).toEqual({});
        });
      });

      it('shows no goal on the collapsed row', () => {
        createWrapper({ props: { eventTypes: ['mention'], goals, goalSupported: false } });

        expect(findRows().at(0).props('goal')).toBe('');
      });

      it('adds no goal for a new condition', async () => {
        createWrapper({ props: { eventTypes: ['mention'], goals, goalSupported: false } });
        await triggerAddEvent();

        await findForm().vm.$emit('save', { typeValue: 'pipeline_hooks', filter: {}, goal: '' });

        expect(lastEmitted('update:goals')).toEqual(goals);
      });
    });
  });

  describe('starting with a schedule', () => {
    const glFeatures = { aiFlowSchedules: true, autonomousServiceAccountExecution: true };
    const timezoneData = [{ identifier: 'America/Chicago', name: 'Central Time', offset: -21600 }];

    const createStartingWrapper = ({ props = {}, provide = {}, attachTo } = {}) =>
      createWrapper({
        props: { startMode: 'scheduled', scheduleSupported: true, compact: true, ...props },
        provide: { glFeatures, timezoneData, userTimezone: 'America/Chicago', ...provide },
        stubs: { FlowTriggerConditionForm },
        attachTo,
      });

    it('opens a new weekly schedule filled with defaults in the user time zone', async () => {
      createStartingWrapper();
      await nextTick();

      expect(findForm().props()).toMatchObject({ mode: 'scheduled', isNew: true });
      expect(findForm().props('filter')).toEqual({
        scheduled: {
          frequency: 'WEEKLY',
          dayOfWeek: expect.any(Number),
          hour: expect.any(Number),
          minute: expect.any(Number),
          timezone: 'America/Chicago',
        },
      });
    });

    it('leaves focus where it is', async () => {
      createStartingWrapper({ attachTo: document.body });
      await nextTick();

      expect(document.activeElement).toBe(document.body);
    });

    describe('when a schedule cannot be added', () => {
      beforeEach(async () => {
        createStartingWrapper({ props: { scheduleSupported: false } });
        await nextTick();
      });

      it('does not open a schedule', () => {
        expect(findForm().exists()).toBe(false);
      });
    });

    it('does not open a schedule within a group namespace', async () => {
      createStartingWrapper({ provide: { isGroupNamespace: true } });
      await nextTick();

      expect(findForm().exists()).toBe(false);
    });

    it('closes the schedule once the target stops supporting schedules', async () => {
      createStartingWrapper();
      await nextTick();
      expect(findForm().exists()).toBe(true);

      await wrapper.setProps({ scheduleSupported: false });

      expect(findForm().exists()).toBe(false);
    });

    describe('when the list is not compact', () => {
      beforeEach(() => {
        createStartingWrapper({ props: { startMode: null, compact: false } });
      });

      it('starts a schedule added from the menu empty', async () => {
        findAddItems()
          .find(({ text }) => text === 'On a schedule')
          .action();
        await nextTick();

        expect(findForm().props('filter')).toEqual({});
      });
    });
  });

  describe('starting with an event', () => {
    beforeEach(() => {
      createWrapper({
        props: { startMode: 'event', compact: true },
        stubs: { FlowTriggerConditionForm },
      });
    });

    it('opens a new event condition with no event type picked', () => {
      expect(findForm().props()).toMatchObject({ mode: 'event', isNew: true, typeValue: null });
    });
  });

  describe('when compact', () => {
    beforeEach(() => {
      createWrapper({ props: { compact: true }, stubs: { GlDisclosureDropdown } });
    });

    it('uses the automation modal copy', () => {
      expect(wrapper.findComponent(CrudComponent).props()).toMatchObject({
        title: 'Runs when',
        description: null,
      });
      expect(findAddDropdown().props('toggleText')).toBe('Add condition');
    });

    it('passes compact to the condition form', async () => {
      await triggerAddEvent();

      expect(findForm().props('compact')).toBe(true);
    });
  });
});
