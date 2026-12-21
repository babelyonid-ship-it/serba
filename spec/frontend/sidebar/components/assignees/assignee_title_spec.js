import { GlLoadingIcon } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { mockTracking, triggerEvent } from 'helpers/tracking_helper';
import Component from '~/sidebar/components/assignees/assignee_title.vue';

describe('AssigneeTitle component', () => {
  let wrapper;

  const createComponent = (props) => {
    return shallowMountExtended(Component, {
      propsData: {
        numberOfAssignees: 0,
        editable: false,
        changing: false,
        ...props,
      },
    });
  };

  const findEditLink = () => wrapper.findByTestId('edit-link');

  describe('assignee title', () => {
    it('renders assignee', () => {
      wrapper = createComponent({
        numberOfAssignees: 1,
        editable: false,
      });

      expect(wrapper.vm.$el.innerText.trim()).toEqual('Assignee');
    });

    it('renders 2 assignees', () => {
      wrapper = createComponent({
        numberOfAssignees: 2,
        editable: false,
      });

      expect(wrapper.vm.$el.innerText.trim()).toEqual('2 Assignees');
    });
  });

  describe('when changing is false', () => {
    it('renders "Edit"', () => {
      wrapper = createComponent({ editable: true });

      expect(findEditLink().text()).toBe('Edit');
    });
  });

  describe('when changing is true', () => {
    it('renders "Edit"', () => {
      wrapper = createComponent({ editable: true, changing: true });

      expect(findEditLink().text()).toBe('Apply');
    });
  });

  it('does not render spinner by default', () => {
    wrapper = createComponent({
      numberOfAssignees: 0,
      editable: false,
    });

    expect(wrapper.findComponent(GlLoadingIcon).exists()).toBe(false);
  });

  describe('when loading', () => {
    beforeEach(() => {
      wrapper = createComponent({
        loading: true,
        numberOfAssignees: 0,
        editable: false,
      });
    });

    it('renders spinner', () => {
      expect(wrapper.findComponent(GlLoadingIcon).exists()).toBe(true);
    });
  });

  describe('when not editable', () => {
    beforeEach(() => {
      wrapper = createComponent({
        numberOfAssignees: 0,
        editable: false,
      });
    });

    it('does not render edit link', () => {
      expect(wrapper.vm.$el.querySelector('.edit-link')).toBeNull();
    });
  });

  describe('when editable', () => {
    beforeEach(() => {
      wrapper = createComponent({
        numberOfAssignees: 0,
        editable: true,
      });
    });

    it('renders edit link', () => {
      expect(wrapper.vm.$el.querySelector('.edit-link')).not.toBeNull();
    });
  });

  describe('when edit is clicked', () => {
    let spy;

    beforeEach(() => {
      wrapper = createComponent({
        numberOfAssignees: 0,
        editable: true,
      });
      spy = mockTracking('_category_', wrapper.element, jest.spyOn);
      triggerEvent('.js-sidebar-dropdown-toggle');
    });

    it('tracks the event', () => {
      expect(spy).toHaveBeenCalledWith('_category_', 'click_edit_button', {
        label: 'right_sidebar',
        property: 'assignee',
      });
    });
  });
});
