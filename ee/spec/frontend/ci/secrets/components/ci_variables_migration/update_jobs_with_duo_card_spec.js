import { GlFormCheckbox } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import UpdateJobsWithDuoCard from 'ee/ci/secrets/components/ci_variables_migration/update_jobs_with_duo_card.vue';

describe('UpdateJobsWithDuoCard', () => {
  it('shows the choice and emits a change', () => {
    const wrapper = shallowMount(UpdateJobsWithDuoCard, { propsData: { checked: true } });
    const checkbox = wrapper.findComponent(GlFormCheckbox);

    checkbox.vm.$emit('change', false);

    expect(checkbox.props('checked')).toBe(true);
    expect(wrapper.emitted('change')).toEqual([[false]]);
  });
});
