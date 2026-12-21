import { GlButton } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';

import WorkItemToggleClosedItems from '~/work_items/components/shared/work_item_toggle_closed_items.vue';

describe('WorkItemToggleClosedItems', () => {
  let wrapper;
  const findShowClosedButton = () => wrapper.findComponent(GlButton);

  const createComponent = ({ numberOfClosedItems = 0 }) => {
    wrapper = shallowMountExtended(WorkItemToggleClosedItems, {
      propsData: {
        numberOfClosedItems,
      },
    });
  };

  describe('when there is 1 closed item', () => {
    let button;

    beforeEach(() => {
      createComponent({ numberOfClosedItems: 1 });
      button = findShowClosedButton();
    });

    it('renders "Show Closed" button with singular text', () => {
      expect(button.exists()).toBe(true);
      expect(button.text()).toBe('Show 1 closed item');
    });
  });

  it('renders "Show Closed" button with plural text for more than 1 closed item', () => {
    createComponent({ numberOfClosedItems: 2 });

    const button = findShowClosedButton();
    expect(button.exists()).toBe(true);
    expect(button.text()).toBe('Show 2 closed items');
  });
});
