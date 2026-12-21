import { nextTick } from 'vue';
import GroupEventsTriggerItems from 'ee/webhooks/components/group_events_trigger_items.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';

describe('GroupEventsTriggerItems', () => {
  let wrapper;

  const createComponent = () => {
    wrapper = shallowMountExtended(GroupEventsTriggerItems, {
      propsData: {
        initialMemberTrigger: false,
        initialProjectTrigger: false,
        initialSubgroupTrigger: true,
      },
    });
  };

  const findProjectTrigger = () => wrapper.findComponentByTestId('projectEvents');
  const findMemberTrigger = () => wrapper.findComponentByTestId('memberEvents');
  const findSubgroupTrigger = () => wrapper.findComponentByTestId('subgroupEvents');

  it('renders Group Event triggers', () => {
    createComponent();

    expect(findMemberTrigger().props('value')).toBe(false);
    expect(findProjectTrigger().props('value')).toBe(false);
    expect(findSubgroupTrigger().props('value')).toBe(true);
    expect(findProjectTrigger().attributes('triggername')).toBe('projectEvents');
    expect(findProjectTrigger().attributes('label')).toBe('Project events');
    expect(findMemberTrigger().attributes('triggername')).toBe('memberEvents');
    expect(findMemberTrigger().attributes('label')).toBe('Member events');
    expect(findSubgroupTrigger().attributes('triggername')).toBe('subgroupEvents');
    expect(findSubgroupTrigger().attributes('label')).toBe('Subgroup events');
  });

  describe('when the triggers emit an input event', () => {
    let memberTrigger;
    let projectTrigger;
    let subgroupTrigger;

    beforeEach(async () => {
      createComponent();
      memberTrigger = findMemberTrigger();
      projectTrigger = findProjectTrigger();
      subgroupTrigger = findSubgroupTrigger();

      await memberTrigger.vm.$emit('input', true);
      await projectTrigger.vm.$emit('input', true);
      await subgroupTrigger.vm.$emit('input', false);

      await nextTick();
    });

    it('updates group triggers data', () => {
      expect(memberTrigger.props('value')).toBe(true);
      expect(projectTrigger.props('value')).toBe(true);
      expect(subgroupTrigger.props('value')).toBe(false);
    });
  });
});
