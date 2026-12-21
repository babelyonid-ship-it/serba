import { GlBadge, GlTableLite, GlLink } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import EventsTable from 'ee/usage_quotas/usage_billing/users/show/components/events_table.vue';
import UserDate from '~/vue_shared/components/user_date.vue';

describe('EventsTable', () => {
  /** @type {import('helpers/vue_test_utils_helper').ExtendedWrapper} */
  let wrapper;

  const mockEvents = [
    {
      timestamp: '2023-12-01T10:30:00Z',
      flowType: 'Code Completion',
      location: {
        name: 'gitlab-org/gitlab',
        webPath: '/gitlab-org/gitlab',
      },
      creditsUsed: 1500,
      sessionLink: 'https://gitlab.com/gitlab-org/gitlab/-/automate/agent-sessions/101',
      billable: true,
      skipReason: null,
    },
    {
      timestamp: '2023-12-01T09:15:00Z',
      flowType: 'Code Generation',
      location: {
        name: 'gitlab-org/gitlabhq',
        webPath: '/gitlab-org/gitlabhq',
      },
      creditsUsed: 75.3333,
      sessionLink: null,
      billable: true,
      skipReason: null,
    },
    {
      timestamp: '2023-12-01T08:45:00Z',
      flowType: 'Orbit - MCP',
      location: null,
      creditsUsed: 25,
      sessionLink: null,
      billable: false,
      skipReason: 'promo',
    },
    {
      timestamp: '2023-12-01T08:30:00Z',
      flowType: 'Agentic Chat',
      location: null,
      creditsUsed: 3,
      sessionLink: null,
      billable: false,
      skipReason: null,
    },
  ];

  const createComponent = (props = {}) => {
    wrapper = mountExtended(EventsTable, {
      propsData: {
        events: mockEvents,
        ...props,
      },
    });
  };

  const findTable = () => wrapper.findComponent(GlTableLite);
  const findTableRows = () => findTable().find('tbody').findAll('tr');
  const findFirstRowCells = () => findTableRows().at(0).findAll('td');

  describe('when events are provided', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the table with correct number of rows', () => {
      expect(findTableRows()).toHaveLength(mockEvents.length);
    });

    it('renders table with correct field headers', () => {
      const tableFields = findTable().props('fields');

      expect(tableFields).toEqual([
        { key: 'timestamp', label: 'Date/Time' },
        { key: 'action', label: 'Action' },
        { key: 'location', label: 'Location' },
        { key: 'creditsUsed', label: 'Credit amount' },
      ]);
    });

    describe('cells rendering', () => {
      /** @type {import('@vue/test-utils').WrapperArray,} */
      let firstRowCells;

      beforeEach(() => {
        firstRowCells = findFirstRowCells();
      });

      it('renders the date and time', () => {
        expect(firstRowCells.at(0).findComponent(UserDate).exists()).toBe(true);
        expect(firstRowCells.at(0).findComponent(UserDate).props('date')).toBe(
          mockEvents[0].timestamp,
        );
      });

      describe('when sessionLink is present', () => {
        let actionLink;
        beforeEach(() => {
          actionLink = firstRowCells.at(1).findComponent(GlLink);
        });

        it('renders action as link', () => {
          expect(actionLink.exists()).toBe(true);
          expect(actionLink.attributes('href')).toBe(mockEvents[0].sessionLink);
          expect(actionLink.text()).toBe(mockEvents[0].flowType);
        });
      });

      describe('when sessionLink is not present', () => {
        let actionCell;
        beforeEach(() => {
          const secondRowCells = findTableRows().at(1).findAll('td');
          actionCell = secondRowCells.at(1);
        });

        it('renders action as plain text', () => {
          expect(actionCell.findComponent(GlLink).exists()).toBe(false);
          expect(actionCell.text()).toBe(mockEvents[1].flowType);
        });
      });

      describe('non-billable badge', () => {
        const findBadge = (row) => findTableRows().at(row).findComponent(GlBadge);

        it('is not rendered for billable events', () => {
          expect(findBadge(0).exists()).toBe(false);
          expect(findBadge(1).exists()).toBe(false);
        });

        it('labels a non-billable event with its skip reason', () => {
          expect(findBadge(2).text()).toBe('Non-billable usage (Promotional)');
        });

        it('labels a non-billable event without a recorded reason as other', () => {
          expect(findBadge(3).text()).toBe('Non-billable usage (Other)');
        });

        describe('when the backend does not report billing', () => {
          beforeEach(() => {
            createComponent({ events: [{ ...mockEvents[2], billable: null, skipReason: null }] });
          });

          it('is not rendered', () => {
            expect(findBadge(0).exists()).toBe(false);
          });
        });
      });

      describe('location cell', () => {
        it('renders location', () => {
          const locationLink = firstRowCells.at(2).findComponent(GlLink);
          expect(locationLink.exists()).toBe(true);
          expect(locationLink.attributes('href')).toBe(mockEvents[0].location.webPath);
          expect(locationLink.text()).toBe(mockEvents[0].location.name);
        });

        describe('when location is null', () => {
          let locationCell;
          beforeEach(() => {
            const thirdRowCells = findTableRows().at(2).findAll('td');
            locationCell = thirdRowCells.at(2);
          });

          it('renders nothing', () => {
            expect(locationCell.findComponent(GlLink).exists()).toBe(false);
            expect(locationCell.text()).toBe('');
          });
        });
      });

      describe('credits used cell', () => {
        it('renders credits amount', () => {
          expect(firstRowCells.at(3).text()).toBe('1.5k');
        });

        it('formats fractional number', () => {
          const secondRowCells = findTableRows().at(1).findAll('td');
          expect(secondRowCells.at(3).text()).toBe('75.33');
        });
      });
    });
  });

  describe('when no events are provided', () => {
    beforeEach(() => {
      createComponent({ events: [] });
    });

    it('renders table with no rows', () => {
      expect(findTableRows()).toHaveLength(0);
    });
  });
});
