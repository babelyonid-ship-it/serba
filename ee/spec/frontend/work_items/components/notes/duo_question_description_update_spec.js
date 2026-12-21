import { GlLoadingIcon, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import DuoQuestionDescriptionUpdate from 'ee/work_items/components/notes/duo_question_description_update.vue';

describe('DuoQuestionDescriptionUpdate', () => {
  let wrapper;

  beforeEach(() => {
    wrapper = shallowMountExtended(DuoQuestionDescriptionUpdate, { stubs: { GlSprintf } });
  });

  it('says that the description is being updated', () => {
    expect(wrapper.text()).toBe('GitLab Duo is updating the description…');
  });

  it('hides the loading icon from screen readers, so it adds no live region of its own', () => {
    expect(wrapper.findComponent(GlLoadingIcon).attributes('aria-hidden')).toBe('true');
  });
});
