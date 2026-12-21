import { nextTick } from 'vue';
import { GlFormRadio, GlFormRadioGroup, GlTableLite, GlCollapsibleListbox } from '@gitlab/ui';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import DuoFoundationalAgentsSettings from 'ee/ai/settings/components/duo_foundational_agents_settings.vue';
import { mockAgentStatuses } from '../../mocks';

describe('DuoFoundationalAgentsSettings', () => {
  let wrapper;

  const createComponent = ({ props = {}, provide = {}, mountFn = shallowMountExtended } = {}) => {
    wrapper = mountFn(DuoFoundationalAgentsSettings, {
      propsData: {
        foundationalAgentsEnabled: true,
        agentStatuses: [],
        ...props,
      },
      provide: {
        showFoundationalAgentsPerAgentAvailability: true,
        isGroupSettings: false,
        ...provide,
      },
      stubs: {
        GlCollapsibleListbox,
      },
    });
  };

  const findEnabledRadio = () => wrapper.findAllComponents(GlFormRadio).at(0);
  const findDisabledRadio = () => wrapper.findAllComponents(GlFormRadio).at(1);
  const findFormRadioGroup = () => wrapper.findComponent(GlFormRadioGroup);
  const findAgentsTable = () => wrapper.findComponent(GlTableLite);
  const findAgentDropdowns = () => wrapper.findAllComponents(GlCollapsibleListbox);
  const findAgentsHeader = () => wrapper.findByTestId('agents-subsection-header');
  const findAgentsDescription = () => wrapper.findByTestId('agents-subsection-description');

  beforeEach(() => {
    createComponent();
  });

  describe('section header and description', () => {
    it('renders the agents section header', () => {
      expect(findAgentsHeader().text()).toBe('Agents');
    });
    it('renders the agents section description', () => {
      expect(findAgentsDescription().text()).toBe(
        'Accomplish specific tasks and get answers to complex questions.',
      );
    });
  });

  describe('foundational agents description', () => {
    describe('on a group page', () => {
      beforeEach(() => {
        createComponent({ provide: { isGroupSettings: true }, mountFn: mountExtended });
      });

      it('says that the agents are available for projects in the group', () => {
        expect(wrapper.text()).toContain(
          'When turned on, foundational agents are available for projects in this group. What are foundational agents?',
        );
      });
    });

    describe('on the instance page', () => {
      beforeEach(() => {
        createComponent({ provide: { isGroupSettings: false }, mountFn: mountExtended });
      });

      it('says that the agents are available for the instance', () => {
        expect(wrapper.text()).toContain(
          'When turned on, foundational agents are available for the instance. What are foundational agents?',
        );
      });
    });
  });

  describe('radio button labels', () => {
    describe('when showFoundationalAgentsPerAgentAvailability is true', () => {
      beforeEach(() => {
        createComponent({ mountFn: mountExtended });
      });

      it('shows "On" and "Off" labels', () => {
        expect(findEnabledRadio().text()).toContain('On');
        expect(findDisabledRadio().text()).toContain('Off');
      });

      it('does not show help text', () => {
        expect(findEnabledRadio().text()).not.toContain(
          'Foundational agents are available for projects in this group.',
        );
        expect(findDisabledRadio().text()).not.toContain('Foundational agents are not available.');
      });
    });

    describe('when showFoundationalAgentsPerAgentAvailability is false', () => {
      beforeEach(() => {
        createComponent({
          provide: { showFoundationalAgentsPerAgentAvailability: false },
          mountFn: mountExtended,
        });
      });

      it('shows "On by default" and "Off by default" labels', () => {
        expect(findEnabledRadio().text()).toContain('On');
        expect(findDisabledRadio().text()).toContain('Off');
      });

      it('shows help text', () => {
        expect(findEnabledRadio().text()).toContain(
          'Foundational agents are available for projects in this group.',
        );
        expect(findDisabledRadio().text()).toContain('Foundational agents are not available.');
      });
    });
  });

  describe('when enabled prop is true', () => {
    it('selects enabled', () => {
      expect(findFormRadioGroup().attributes('checked')).toBe('true');
    });
  });

  describe('when enabled radio button is selected', () => {
    it('emits change event', async () => {
      findFormRadioGroup().vm.$emit('input', true);
      await nextTick();

      expect(wrapper.emitted('change')).toHaveLength(1);
      expect(wrapper.emitted('change')).toEqual([[true]]);
    });
  });

  describe('when disabled radio button is selected', () => {
    it('emits change event', async () => {
      findFormRadioGroup().vm.$emit('input', false);
      await nextTick();

      expect(wrapper.emitted('change')).toHaveLength(1);
      expect(wrapper.emitted('change')).toEqual([[false]]);
    });
  });

  describe('agents table', () => {
    describe('when feature flag is disabled', () => {
      beforeEach(() => {
        createComponent({
          provide: { showFoundationalAgentsPerAgentAvailability: false },
        });
      });

      it('does not render the agents table', () => {
        expect(findAgentsTable().exists()).toBe(false);
      });
    });

    describe('when the feature flag is enabled', () => {
      describe('when agentStatuses is empty', () => {
        beforeEach(() => {
          createComponent({
            props: { agentStatuses: [] },
          });
        });

        it('does not render the agents table', () => {
          expect(findAgentsTable().exists()).toBe(false);
        });
      });

      describe('when agentStatuses has items', () => {
        beforeEach(() => {
          createComponent({
            props: { agentStatuses: mockAgentStatuses },
            mountFn: mountExtended,
          });
        });

        it('renders the agents table', () => {
          expect(findAgentsTable().exists()).toBe(true);
          expect(findAgentsTable().props('items')).toEqual(mockAgentStatuses);
        });

        it('sets dropdown selected state based on agent enabled status', () => {
          expect(findAgentDropdowns().at(0).props('selected')).toBe('enabled');
          expect(findAgentDropdowns().at(1).props('selected')).toBe('disabled');
          expect(findAgentDropdowns().at(2).props('selected')).toBe('use_default');
        });

        it.each`
          defaultEnabledValue | expectedToggleText
          ${true}             | ${'Use default (On)'}
          ${false}            | ${'Use default (Off)'}
        `(
          'sets dropdown toggle text based on agent enabled status and default value',
          ({ defaultEnabledValue, expectedToggleText }) => {
            createComponent({
              props: {
                foundationalAgentsEnabled: defaultEnabledValue,
                agentStatuses: mockAgentStatuses,
              },
              mountFn: mountExtended,
            });

            expect(findAgentDropdowns().at(0).props('toggleText')).toBe('On');
            expect(findAgentDropdowns().at(1).props('toggleText')).toBe('Off');
            expect(findAgentDropdowns().at(2).props('toggleText')).toBe(expectedToggleText);
          },
        );

        describe.each`
          optionValue      | expectedValue
          ${'disabled'}    | ${false}
          ${'enabled'}     | ${true}
          ${'use_default'} | ${null}
        `(
          'when the dropdown selection value is updated to: $optionValue',
          ({ optionValue, expectedValue }) => {
            beforeEach(async () => {
              findAgentDropdowns().at(0).vm.$emit('select', optionValue);
              await nextTick();
            });

            it('emits agent-toggle event', () => {
              expect(wrapper.emitted('agent-toggle')[0][0]).toEqual([
                { reference: 'security-analyst', name: 'Security Analyst', enabled: expectedValue },
                { reference: 'code-reviewer', name: 'Code Reviewer', enabled: false },
                { reference: 'test-agent', name: 'Test Agent', enabled: null },
              ]);
            });
          },
        );
      });
    });
  });
});
