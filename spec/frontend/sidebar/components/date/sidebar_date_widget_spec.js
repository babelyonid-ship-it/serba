import { GlDatepicker } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import SidebarDateWidget from '~/sidebar/components/date/sidebar_date_widget.vue';
import SidebarFormattedDate from '~/sidebar/components/date/sidebar_formatted_date.vue';
import SidebarInheritDate from '~/sidebar/components/date/sidebar_inherit_date.vue';
import SidebarEditableItem from '~/sidebar/components/sidebar_editable_item.vue';
import epicStartDateQuery from '~/sidebar/queries/epic_start_date.query.graphql';
import issueDueDateQuery from '~/sidebar/queries/issue_due_date.query.graphql';
import issueDueDateSubscription from '~/graphql_shared/subscriptions/work_item_dates.subscription.graphql';
import {
  issuableDueDateResponse,
  issuableStartDateResponse,
  issueDueDateSubscriptionResponse,
} from '../../mock_data';

jest.mock('~/alert');

Vue.use(VueApollo);

describe('Sidebar date Widget', () => {
  let wrapper;
  let fakeApollo;
  const date = '2021-04-15';

  const findEditableItem = () => wrapper.findComponent(SidebarEditableItem);
  const findPopoverIcon = () => wrapper.find('[data-testid="inherit-date-popover"]');
  const findDatePicker = () => wrapper.findComponent(GlDatepicker);

  const createComponent = ({
    dueDateQueryHandler = jest.fn().mockResolvedValue(issuableDueDateResponse()),
    startDateQueryHandler = jest.fn().mockResolvedValue(issuableStartDateResponse()),
    dueDateSubscriptionHandler = jest.fn().mockResolvedValue(issueDueDateSubscriptionResponse()),
    canInherit = false,
    dateType = undefined,
    issuableType = 'issue',
  } = {}) => {
    fakeApollo = createMockApollo([
      [issueDueDateQuery, dueDateQueryHandler],
      [epicStartDateQuery, startDateQueryHandler],
      [issueDueDateSubscription, dueDateSubscriptionHandler],
    ]);

    wrapper = shallowMount(SidebarDateWidget, {
      apolloProvider: fakeApollo,
      provide: {
        canUpdate: true,
      },
      propsData: {
        fullPath: 'group/project',
        iid: '1',
        issuableType,
        canInherit,
        dateType,
      },
      stubs: {
        SidebarEditableItem,
        GlDatepicker,
      },
    });
  };

  afterEach(() => {
    fakeApollo = null;
  });

  describe('when query is loading', () => {
    it('passes a `loading` prop as true to editable item', () => {
      createComponent();

      expect(findEditableItem().props('loading')).toBe(true);
    });
  });

  it('dateType is due date by default', () => {
    createComponent();

    expect(wrapper.text()).toContain('Due date');
  });

  it('does not display icon popover by default', () => {
    createComponent();

    expect(findPopoverIcon().exists()).toBe(false);
  });

  it('does not render GlDatePicker', () => {
    createComponent();

    expect(findDatePicker().exists()).toBe(false);
  });

  describe('when issuable has no due date', () => {
    beforeEach(async () => {
      createComponent({
        dueDateQueryHandler: jest.fn().mockResolvedValue(issuableDueDateResponse(null)),
      });
      await waitForPromises();
    });

    it('passes a `loading` prop as false to editable item', () => {
      expect(findEditableItem().props('loading')).toBe(false);
    });
  });

  describe('when issue has due date', () => {
    beforeEach(async () => {
      createComponent({
        dueDateQueryHandler: jest.fn().mockResolvedValue(issuableDueDateResponse(date)),
      });
      await waitForPromises();
    });

    it('passes a `loading` prop as false to editable item', () => {
      expect(findEditableItem().props('loading')).toBe(false);
    });

    it('uses a correct prop to set the initial date and first day of the week for GlDatePicker', () => {
      expect(findDatePicker().props()).toMatchObject({
        value: new Date(date),
        autocomplete: 'off',
        defaultDate: expect.any(Object),
      });
    });

    it('renders GlDatePicker', () => {
      expect(findDatePicker().exists()).toBe(true);
    });
  });

  describe('real time issue due date feature', () => {
    it('should call the subscription', async () => {
      const dueDateSubscriptionHandler = jest
        .fn()
        .mockResolvedValue(issueDueDateSubscriptionResponse());
      createComponent({ dueDateSubscriptionHandler });
      await waitForPromises();

      expect(dueDateSubscriptionHandler).toHaveBeenCalled();
    });
  });

  describe.each`
    canInherit | formattedDateExists | inheritDateExists
    ${true}    | ${false}            | ${true}
    ${false}   | ${true}             | ${false}
  `('when canInherit is $canInherit', ({ canInherit, formattedDateExists, inheritDateExists }) => {
    beforeEach(async () => {
      createComponent({ canInherit });
      await waitForPromises();
    });

    it(`SidebarFormattedDate display is ${formattedDateExists}`, () => {
      expect(wrapper.findComponent(SidebarFormattedDate).exists()).toBe(formattedDateExists);
    });

    it(`SidebarInheritDate display is ${inheritDateExists}`, () => {
      expect(wrapper.findComponent(SidebarInheritDate).exists()).toBe(inheritDateExists);
    });
  });

  describe('when canInherit is true and date is loading', () => {
    it('does not render SidebarInheritDate', () => {
      createComponent({ canInherit: true });

      expect(wrapper.findComponent(SidebarInheritDate).exists()).toBe(false);
    });
  });

  describe('when query is rejected', () => {
    beforeEach(async () => {
      createComponent({
        dueDateQueryHandler: jest.fn().mockRejectedValue('Houston, we have a problem'),
      });
      await waitForPromises();
    });

    it('displays an alert message', () => {
      expect(createAlert).toHaveBeenCalled();
    });
  });

  describe.each`
    dateType       | text            | mockedResponse               | issuableType | queryHandler
    ${'dueDate'}   | ${'Due date'}   | ${issuableDueDateResponse}   | ${'issue'}   | ${'dueDateQueryHandler'}
    ${'startDate'} | ${'Start date'} | ${issuableStartDateResponse} | ${'epic'}    | ${'startDateQueryHandler'}
  `(
    'when dateType is $dateType',
    ({ dateType, text, mockedResponse, issuableType, queryHandler }) => {
      beforeEach(async () => {
        createComponent({
          dateType,
          issuableType,
          [queryHandler]: jest.fn().mockResolvedValue(mockedResponse(date)),
        });
        await waitForPromises();
      });

      it(`renders ${text}`, () => {
        expect(wrapper.text()).toContain(text);
      });
    },
  );

  describe('when issuable can inherit date', () => {
    beforeEach(() => {
      createComponent({ canInherit: true });
    });

    it('displays icon popover', () => {
      expect(findPopoverIcon().exists()).toBe(true);
    });
  });
});
