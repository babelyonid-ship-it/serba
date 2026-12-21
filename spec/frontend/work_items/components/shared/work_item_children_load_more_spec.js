import { GlButton, GlLoadingIcon } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';

import WorkItemChildrenLoadMore from '~/work_items/components/shared/work_item_children_load_more.vue';

describe('WorkItemChildrenLoadMore', () => {
  let wrapper;
  const findLoadMoreButton = () => wrapper.findComponent(GlButton);
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);

  const createComponent = (fetchNextPageInProgress = false, props = {}) => {
    wrapper = shallowMountExtended(WorkItemChildrenLoadMore, {
      propsData: {
        fetchNextPageInProgress,
        ...props,
      },
    });
  };

  it('passes ariaLabel to the button', () => {
    createComponent(false, { ariaLabel: 'Load more To do list items' });

    expect(findLoadMoreButton().attributes('aria-label')).toBe('Load more To do list items');
  });

  describe('when fetchNextPageInProgress is false', () => {
    let button;

    beforeEach(() => {
      createComponent();

      button = findLoadMoreButton();
    });

    it('renders "Load more" button', () => {
      expect(button.exists()).toBe(true);
      expect(button.text()).toBe('Load more');
    });
  });

  describe('when fetchNextPageInProgress is true', () => {
    let loadingIcon;

    beforeEach(() => {
      createComponent(true);

      loadingIcon = findLoadingIcon();
    });

    it('renders loading icon', () => {
      expect(loadingIcon.exists()).toBe(true);
    });
  });
});
