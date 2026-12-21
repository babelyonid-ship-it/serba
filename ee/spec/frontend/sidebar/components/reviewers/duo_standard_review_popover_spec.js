import { GlLink, GlPopover } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import DuoStandardReviewPopover from 'ee/sidebar/components/reviewers/duo_standard_review_popover.vue';
import { STANDARD_REVIEW_HELP_PATH } from 'ee/sidebar/components/reviewers/constants';

describe('DuoStandardReviewPopover', () => {
  let wrapper;
  const target = () => document.body;

  const findPopover = () => wrapper.findComponent(GlPopover);

  beforeEach(() => {
    wrapper = shallowMount(DuoStandardReviewPopover, {
      propsData: { target },
      stubs: { GlPopover },
    });
  });

  it('opens on hover and focus of the target', () => {
    expect(findPopover().props()).toMatchObject({ target, triggers: 'hover focus' });
  });

  it('explains Standard reviews', () => {
    expect(findPopover().text()).toContain(
      'Choose Standard when you want a thorough review of complex changes, where GitLab Duo explores more of the codebase. Standard reviews take longer and use variable pricing.',
    );
  });

  it('links to the review level docs', () => {
    expect(wrapper.findComponent(GlLink).attributes('href')).toBe(STANDARD_REVIEW_HELP_PATH);
  });
});
