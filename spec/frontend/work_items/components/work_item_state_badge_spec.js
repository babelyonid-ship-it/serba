import { GlBadge, GlLink, GlSprintf } from '@gitlab/ui';
import { mount } from '@vue/test-utils';
import { STATE_OPEN, STATE_CLOSED } from '~/work_items/constants';
import WorkItemStateBadge from '~/work_items/components/work_item_state_badge.vue';

describe('WorkItemStateBadge', () => {
  let wrapper;

  const createComponent = ({
    workItemState = STATE_OPEN,
    movedToWorkItemUrl = '',
    duplicatedToWorkItemUrl = '',
    promotedToEpicUrl = '',
  } = {}) => {
    wrapper = mount(WorkItemStateBadge, {
      propsData: {
        workItemState,
        movedToWorkItemUrl,
        duplicatedToWorkItemUrl,
        promotedToEpicUrl,
      },
    });
  };

  const findStatusBadge = () => wrapper.findComponent(GlBadge);
  const findGlSprintf = () => wrapper.findComponent(GlSprintf);
  const findGlLink = () => wrapper.findComponent(GlLink);

  describe.each`
    state           | stateText   | variant
    ${STATE_OPEN}   | ${'Open'}   | ${'success'}
    ${STATE_CLOSED} | ${'Closed'} | ${'info'}
  `('when the work item state is "$state"', ({ state, stateText, variant }) => {
    beforeEach(() => {
      createComponent({ workItemState: state });
    });

    it('renders text as the state text without an icon', () => {
      expect(findStatusBadge().props('icon')).toBeNull();
      expect(findStatusBadge().props('variant')).toBe(variant);
      expect(findStatusBadge().text()).toBe(stateText);
    });
  });

  describe('closed state with link', () => {
    describe.each`
      attribute                    | url                                | expectedText
      ${'movedToWorkItemUrl'}      | ${'http://example.com/moved'}      | ${'Closed (moved)'}
      ${'duplicatedToWorkItemUrl'} | ${'http://example.com/duplicated'} | ${'Closed (duplicated)'}
      ${'promotedToEpicUrl'}       | ${'http://example.com/epic'}       | ${'Closed (promoted)'}
    `('when $attribute is present on work item', ({ attribute, url, expectedText }) => {
      beforeEach(() => {
        createComponent({
          workItemState: STATE_CLOSED,
          [attribute]: url,
        });
      });

      it('renders correct text and link', () => {
        expect(findGlSprintf().exists()).toBe(true);
        expect(wrapper.text()).toContain(expectedText);
        expect(findGlLink().attributes('href')).toBe(url);
      });
    });
  });
});
