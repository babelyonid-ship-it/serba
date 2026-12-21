import { GlBadge, GlDisclosureDropdown, GlIcon, GlToggle, GlTruncate } from '@gitlab/ui';
import { useFakeDate } from 'helpers/fake_date';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import AutomationRow from 'ee/ai/duo_agents_platform/pages/flow_triggers/index/components/automation_row.vue';
import ScheduledTriggersDisabledBadge from 'ee/ai/duo_agents_platform/components/common/scheduled_triggers_disabled_badge.vue';
import {
  FLOW_TRIGGER_MODE_SCHEDULE,
  SCHEDULE_FREQUENCY_DAILY,
} from 'ee/ai/duo_agents_platform/constants';
import { FLOW_TRIGGERS_SHOW_ROUTE } from 'ee/ai/duo_agents_platform/router/constants';
import {
  mockFlowTriggerFactory,
  mockLastRunFactory,
  mockScheduleLastRunFactory,
  mockTrigger,
} from '../../mocks';

describe('AutomationRow', () => {
  let wrapper;

  const findDescription = () => wrapper.findComponentByTestId('automation-description');
  const findConditions = () => wrapper.findByTestId('automation-conditions');
  const findToggle = () => wrapper.findComponent(GlToggle);
  const findDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findBadge = () => wrapper.findComponent(GlBadge);
  const findScheduledTriggersDisabledBadge = () =>
    wrapper.findComponent(ScheduledTriggersDisabledBadge);
  const findRunningSessions = () => wrapper.findByTestId('automation-running-sessions');
  const findLastRunError = () => wrapper.findComponentByTestId('automation-last-run-error');

  const timezoneData = [
    { identifier: 'America/New_York', name: 'Eastern Time (US & Canada)', offset: -18000 },
  ];

  const createComponent = ({
    automation = mockTrigger,
    isToggling = false,
    isSelected = false,
    glAbilities = {
      createAiFlowTrigger: true,
      updateAiFlowTrigger: true,
      deleteAiFlowTrigger: true,
    },
    duoSettings = {},
  } = {}) => {
    wrapper = shallowMountExtended(AutomationRow, {
      propsData: { automation, isToggling, isSelected },
      provide: { timezoneData, glAbilities, duoSettings },
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
      mocks: { $route: { query: { foo: 'bar' } } },
    });
  };

  it('renders the description as a link to the automation that keeps the query', () => {
    createComponent();

    expect(findDescription().text()).toBe('Test trigger');
    expect(findDescription().attributes('data-automation-id')).toBe(mockTrigger.id);
    expect(findDescription().props('to')).toEqual({
      name: FLOW_TRIGGERS_SHOW_ROUTE,
      params: { id: 1 },
      query: { foo: 'bar' },
    });
  });

  describe('scheduled automations disabled badge', () => {
    const scheduledAutomation = () =>
      mockFlowTriggerFactory({
        filter: {
          [FLOW_TRIGGER_MODE_SCHEDULE]: {
            frequency: SCHEDULE_FREQUENCY_DAILY,
            minute: 0,
            hour: 9,
            timezone: 'Etc/UTC',
          },
        },
      });

    describe('when the setting is off', () => {
      beforeEach(() => {
        createComponent({
          automation: scheduledAutomation(),
          duoSettings: { duoScheduledTriggersEnabled: false },
        });
      });

      it('marks a scheduled automation as not running', () => {
        expect(findScheduledTriggersDisabledBadge().props('scheduled')).toBe(true);
      });
    });

    it('does not mark an inactive automation as running on a schedule', () => {
      createComponent({
        automation: mockFlowTriggerFactory({ ...scheduledAutomation(), active: false }),
        duoSettings: { duoScheduledTriggersEnabled: false },
      });

      expect(findScheduledTriggersDisabledBadge().props('active')).toBe(false);
    });

    it('lifts the badge above the stretched row link', () => {
      createComponent({
        automation: scheduledAutomation(),
        duoSettings: { duoScheduledTriggersEnabled: false },
      });

      expect(findScheduledTriggersDisabledBadge().classes()).toContain('gl-relative');
    });

    it('does not mark an event-driven automation as scheduled', () => {
      createComponent({ duoSettings: { duoScheduledTriggersEnabled: false } });

      expect(findScheduledTriggersDisabledBadge().props('scheduled')).toBe(false);
    });
  });

  describe.each([true, false])('when isSelected is %s', (isSelected) => {
    beforeEach(() => {
      createComponent({ isSelected });
    });

    it('applies the selected background', () => {
      expect(wrapper.classes('gl-bg-strong')).toBe(isSelected);
    });
  });

  it.each`
    case                                           | filter                                                                                                                         | icon                | text                                                   | beta
    ${'event conditions'}                          | ${{}}                                                                                                                          | ${'trigger-source'} | ${'Mention, Assign'}                                   | ${false}
    ${'schedule summary with a known timezone'}    | ${{ [FLOW_TRIGGER_MODE_SCHEDULE]: { frequency: SCHEDULE_FREQUENCY_DAILY, minute: 0, hour: 9, timezone: 'America/New_York' } }} | ${'clock'}          | ${'Daily at 09:00 [UTC-5] Eastern Time (US & Canada)'} | ${true}
    ${'schedule summary with an unknown timezone'} | ${{ [FLOW_TRIGGER_MODE_SCHEDULE]: { frequency: SCHEDULE_FREQUENCY_DAILY, minute: 0, hour: 9, timezone: 'Etc/UTC' } }}          | ${'clock'}          | ${'Daily at 09:00 Etc/UTC'}                            | ${true}
  `('renders the $case', ({ filter, icon, text, beta }) => {
    createComponent({ automation: mockFlowTriggerFactory({ filter }) });

    expect(findConditions().findComponent(GlIcon).props('name')).toBe(icon);
    expect(findConditions().findComponent(GlTruncate).props('text')).toBe(text);
    expect(wrapper.findByTestId('automation-schedule-beta-badge').exists()).toBe(beta);
  });

  describe('last run', () => {
    useFakeDate(2026, 9, 13, 11);

    describe('when the automation has no runs', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders a "Never run" badge without a tooltip', () => {
        expect(findBadge().props()).toMatchObject({ variant: 'neutral', icon: 'status-neutral' });
        expect(findBadge().text()).toBe('Never run');
        expect(findBadge().attributes('title')).toBeUndefined();
        expect(findBadge().attributes('tabindex')).toBeUndefined();
      });
    });

    it.each`
      case            | lastRun                                                               | variant      | text                | title
      ${'finished'}   | ${mockLastRunFactory()}                                               | ${'success'} | ${'Succeeded'}      | ${'Finished 58 minutes ago'}
      ${'unfinished'} | ${mockLastRunFactory({ status: 'AWAITING_INPUT', finishedAt: null })} | ${'warning'} | ${'Awaiting input'} | ${'Started 1 hour ago'}
      ${'skipped'}    | ${mockScheduleLastRunFactory()}                                       | ${'warning'} | ${'Skipped'}        | ${'Skipped 30 minutes ago'}
    `(
      'renders a focusable status badge with the time for a $case run',
      ({ lastRun, variant, text, title }) => {
        createComponent({ automation: mockFlowTriggerFactory({ lastRun }) });

        expect(findBadge().props('variant')).toBe(variant);
        expect(findBadge().text()).toBe(text);
        expect(findBadge().attributes()).toMatchObject({ title, tabindex: '0' });
      },
    );

    describe.each`
      runningCount | text
      ${1}         | ${'1 session'}
      ${2}         | ${'2 sessions'}
    `(
      'when the last run carries no reason and runningCount is $runningCount',
      ({ runningCount, text }) => {
        beforeEach(() => {
          createComponent({
            automation: mockFlowTriggerFactory({
              runningCount,
              lastRun: mockLastRunFactory({ status: 'RUNNING', error: null }),
            }),
          });
        });

        it('renders the session count', () => {
          expect(findRunningSessions().text()).toBe(text);
          expect(findLastRunError().exists()).toBe(false);
        });
      },
    );

    describe('when the last run has a failure reason', () => {
      beforeEach(() => {
        createComponent({
          automation: mockFlowTriggerFactory({
            runningCount: 1,
            lastRun: mockLastRunFactory({ status: 'SKIPPED', error: 'Boom' }),
          }),
        });
      });

      it('renders the reason in place of the session count', () => {
        expect(findLastRunError().props('text')).toBe('Boom');
        expect(findRunningSessions().exists()).toBe(false);
      });
    });

    it('falls back to "Unknown", not "Never run", for a status this bundle does not know', () => {
      createComponent({
        automation: mockFlowTriggerFactory({
          lastRun: mockLastRunFactory({ status: 'STATUS_ADDED_AFTER_THIS_BUNDLE' }),
        }),
      });

      expect(findBadge().props()).toMatchObject({ variant: 'neutral', icon: 'status-neutral' });
      expect(findBadge().text()).toBe('Unknown');
      expect(findBadge().attributes('title')).toBe('Finished 58 minutes ago');
    });

    describe('when no session is running', () => {
      beforeEach(() => {
        createComponent({
          automation: mockFlowTriggerFactory({
            runningCount: 0,
            lastRun: mockLastRunFactory({ status: 'FAILED', error: 'Flow not found' }),
          }),
        });
      });

      it('renders the error of the last run', () => {
        expect(findLastRunError().props()).toMatchObject({
          text: 'Flow not found',
          withTooltip: true,
        });
        expect(findLastRunError().attributes('tabindex')).toBe('0');
      });
    });

    it('renders the reason of a skipped last run', () => {
      createComponent({
        automation: mockFlowTriggerFactory({
          runningCount: 0,
          lastRun: mockLastRunFactory({
            status: 'SKIPPED',
            error: 'No GitLab Credits remain for this billing period.',
          }),
        }),
      });

      expect(findLastRunError().props('text')).toBe(
        'No GitLab Credits remain for this billing period.',
      );
    });
  });

  it('renders the toggle with a stable label and emits toggle on change', () => {
    createComponent({ isToggling: true });

    expect(findToggle().props()).toMatchObject({
      value: true,
      isLoading: true,
      disabled: false,
      label: 'Turn automation on or off: Test trigger',
    });

    findToggle().vm.$emit('change', false);

    expect(wrapper.emitted('toggle')).toEqual([[{ id: mockTrigger.id, active: false }]]);
  });

  it('renders the edit and delete actions', () => {
    createComponent();

    const [edit, remove] = findDropdown().props('items');

    expect(edit.text).toBe('Edit automation');
    expect(remove.text).toBe('Delete automation');

    edit.action();
    remove.action();

    expect(wrapper.emitted('edit')).toEqual([[mockTrigger]]);
    expect(wrapper.emitted('delete')).toEqual([[mockTrigger.id]]);
  });

  describe('when event types have different goals', () => {
    let automation;

    beforeEach(() => {
      automation = mockFlowTriggerFactory({ goals: { mention: 'Review', assign: 'Fix' } });
      createComponent({ automation });
      findDropdown().props('items')[0].action();
    });

    it('emits edit', () => {
      expect(wrapper.emitted('edit')).toEqual([[automation]]);
    });
  });

  it('disables the toggle and hides the actions without the ability to manage', () => {
    createComponent({
      glAbilities: {
        createAiFlowTrigger: false,
        updateAiFlowTrigger: false,
        deleteAiFlowTrigger: false,
      },
    });

    expect(findToggle().props('disabled')).toBe(true);
    expect(findDropdown().exists()).toBe(false);
  });

  it('shows only the edit action and enables the toggle with only the update ability', () => {
    createComponent({ glAbilities: { updateAiFlowTrigger: true } });

    expect(findToggle().props('disabled')).toBe(false);
    expect(
      findDropdown()
        .props('items')
        .map(({ text }) => text),
    ).toEqual(['Edit automation']);
  });

  it('shows only the delete action and disables the toggle with only the delete ability', () => {
    createComponent({ glAbilities: { deleteAiFlowTrigger: true } });

    expect(findToggle().props('disabled')).toBe(true);
    expect(
      findDropdown()
        .props('items')
        .map(({ text }) => text),
    ).toEqual(['Delete automation']);
  });

  describe('when the automation is inherited from the top-level group', () => {
    const inheritedAutomation = ({ canManageGroup }) =>
      mockFlowTriggerFactory({
        aiCatalogItemConsumer: {
          ...mockTrigger.aiCatalogItemConsumer,
          consumerKind: 'INHERITANCE',
          webPath: '/groups/my-group/-/automate/flows/10',
          group: { id: 'gid://gitlab/Group/1', fullName: 'My Group', __typename: 'Group' },
          userPermissions: {
            adminAiCatalogItemConsumer: canManageGroup,
            __typename: 'AiCatalogItemConsumerPermissions',
          },
        },
      });

    const findInheritedBadge = () => wrapper.findByTestId('automation-inherited-badge');
    const findToggleWrapper = () => wrapper.findByTestId('automation-toggle-wrapper');

    describe.each`
      canManageGroup
      ${true}
      ${false}
    `('when canManageGroup is $canManageGroup', ({ canManageGroup }) => {
      beforeEach(() => {
        createComponent({ automation: inheritedAutomation({ canManageGroup }) });
      });

      it('shows the group badge and disables the toggle', () => {
        expect(findInheritedBadge().text()).toBe('Enabled by My Group');
        expect(findToggle().props('disabled')).toBe(true);
      });
    });

    describe('when the user can manage the group', () => {
      beforeEach(() => {
        createComponent({ automation: inheritedAutomation({ canManageGroup: true }) });
      });

      it('shows only an action that edits the automation in the group', () => {
        expect(findDropdown().props('items')).toEqual([
          { text: 'Edit in My Group', href: '/groups/my-group/-/automate/flows/10' },
        ]);
      });

      it('explains the disabled toggle in a focusable tooltip', () => {
        expect(getBinding(findToggleWrapper().element, 'gl-tooltip').value).toBe(
          'Managed by My Group.',
        );
        expect(findToggleWrapper().attributes('tabindex')).toBe('0');
      });
    });

    describe('when the user cannot manage the group', () => {
      beforeEach(() => {
        createComponent({ automation: inheritedAutomation({ canManageGroup: false }) });
      });

      it('does not render the actions', () => {
        expect(findDropdown().exists()).toBe(false);
      });

      it('explains the disabled toggle in a focusable tooltip', () => {
        expect(getBinding(findToggleWrapper().element, 'gl-tooltip').value).toBe(
          'Contact a maintainer of My Group to edit.',
        );
        expect(findToggleWrapper().attributes('tabindex')).toBe('0');
      });
    });
  });

  it('does not show the group badge or a toggle tooltip for a direct automation', () => {
    createComponent();

    expect(wrapper.findByTestId('automation-inherited-badge').exists()).toBe(false);
    expect(
      getBinding(wrapper.findByTestId('automation-toggle-wrapper').element, 'gl-tooltip').value,
    ).toBe(null);
    expect(
      wrapper.findByTestId('automation-toggle-wrapper').attributes('tabindex'),
    ).toBeUndefined();
  });
});
