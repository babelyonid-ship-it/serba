import { GlButton } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import AddContextCommitsModalTrigger from '~/add_context_commits_modal/components/add_context_commits_modal_trigger.vue';
import eventHub from '~/add_context_commits_modal/event_hub';

describe('AddContextCommitsModalTrigger', () => {
  let wrapper;

  const createComponent = () => {
    wrapper = shallowMount(AddContextCommitsModalTrigger, {
      propsData: {
        contextCommitsEmpty: true,
      },
    });
  };

  const findButton = () => wrapper.findComponent(GlButton);

  describe('when clicked', () => {
    beforeEach(() => {
      jest.spyOn(eventHub, '$emit');
      createComponent();
      findButton().vm.$emit('click');
    });

    it('opens the modal', () => {
      expect(eventHub.$emit).toHaveBeenCalledWith('open-modal');
    });
  });
});
