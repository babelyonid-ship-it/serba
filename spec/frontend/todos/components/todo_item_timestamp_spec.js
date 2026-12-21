import { shallowMount } from '@vue/test-utils';
import TodoItemTimestamp from '~/todos/components/todo_item_timestamp.vue';
import TodoSnoozedTimestamp from '~/todos/components/todo_snoozed_timestamp.vue';
import { useFakeDate } from 'helpers/fake_date';
import { MR_REVIEW_REQUEST_TODO } from '../mock_data';

describe('TodoItemTimestamp', () => {
  let wrapper;

  const mockCurrentTime = new Date('2024-12-18T13:24:00');
  const mockForAnHour = '2024-12-18T14:24:00';
  const mockYesterday = '2024-12-17T08:00:00';

  useFakeDate(mockCurrentTime);

  const findTodoSnoozedTimestamp = () => wrapper.findComponent(TodoSnoozedTimestamp);

  const createComponent = (props = {}) => {
    wrapper = shallowMount(TodoItemTimestamp, {
      propsData: {
        todo: {
          ...MR_REVIEW_REQUEST_TODO,
        },
        ...props,
      },
    });
  };

  describe('snoozed to-do items', () => {
    describe('when the item is not snoozed', () => {
      beforeEach(() => {
        createComponent({ isSnoozed: false });
      });

      it('does not render the TodoSnoozedTimestamp component', () => {
        expect(findTodoSnoozedTimestamp().exists()).toBe(false);
      });
    });

    describe('when the item is snoozed until a future date', () => {
      let component;

      beforeEach(() => {
        createComponent({
          todo: {
            ...MR_REVIEW_REQUEST_TODO,
            snoozedUntil: mockForAnHour,
          },
          isSnoozed: true,
        });
        component = findTodoSnoozedTimestamp();
      });

      it('renders the TodoSnoozedTimestamp component', () => {
        expect(component.exists()).toBe(true);
        expect(component.props('snoozedUntil')).toBe(mockForAnHour);
        expect(component.props('hasReachedSnoozeTimestamp')).toBe(false);
      });
    });

    describe('when the item has reached its snooze time', () => {
      let component;

      beforeEach(() => {
        createComponent({
          todo: {
            ...MR_REVIEW_REQUEST_TODO,
            snoozedUntil: mockYesterday,
          },
          isSnoozed: false,
        });
        component = findTodoSnoozedTimestamp();
      });

      it('renders the TodoSnoozedTimestamp component', () => {
        expect(component.exists()).toBe(true);
        expect(component.props('snoozedUntil')).toBe(mockYesterday);
        expect(component.props('hasReachedSnoozeTimestamp')).toBe(true);
      });
    });
  });
});
