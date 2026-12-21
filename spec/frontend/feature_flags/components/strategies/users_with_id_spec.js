import { GlFormTextarea } from '@gitlab/ui';
import { mount } from '@vue/test-utils';
import UsersWithId from '~/feature_flags/components/strategies/users_with_id.vue';
import { usersWithIdStrategy } from '../../mock_data';

const DEFAULT_PROPS = {
  strategy: usersWithIdStrategy,
};

describe('~/feature_flags/components/users_with_id.vue', () => {
  let wrapper;
  let textarea;

  const factory = (props = {}) => mount(UsersWithId, { propsData: { ...DEFAULT_PROPS, ...props } });

  beforeEach(() => {
    wrapper = factory();
    textarea = wrapper.findComponent(GlFormTextarea);
  });

  it('displays the current value of the parameters', () => {
    expect(textarea.element.value).toBe(usersWithIdStrategy.parameters.userIds);
  });

  describe('when the IDs change', () => {
    beforeEach(() => {
      textarea.setValue('4,5,6');
    });

    it('emits a change event', () => {
      expect(wrapper.emitted('change')).toEqual([[{ parameters: { userIds: '4,5,6' } }]]);
    });
  });
});
