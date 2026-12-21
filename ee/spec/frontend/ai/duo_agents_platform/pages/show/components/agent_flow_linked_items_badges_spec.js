import { GlBadge } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import waitForPromises from 'helpers/wait_for_promises';
import AgentFlowLinkedItemsBadges from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_linked_items_badges.vue';

const createItem = (id, route) => ({
  id: `gid://gitlab/WorkItem/${id}`,
  icon: 'work-item-issue',
  text: `#${id} Item ${id}`,
  href: `/items/${id}`,
  route,
});

const sourceRow = {
  id: 'linked-items-source',
  label: 'Source',
  items: [createItem(1, { name: 'show', params: { id: '1' } })],
};
const createdRow = {
  id: 'linked-items-created',
  label: 'Created',
  items: [createItem(2), createItem(3), createItem(4)],
};

describe('AgentFlowLinkedItemsBadges', () => {
  let wrapper;
  let mockRouter;

  const createComponent = ({ rows = [sourceRow, createdRow] } = {}) => {
    mockRouter = { push: jest.fn() };
    wrapper = shallowMountExtended(AgentFlowLinkedItemsBadges, {
      propsData: { rows },
      directives: {
        GlResizeObserver: createMockDirective('gl-resize-observer'),
      },
      mocks: { $router: mockRouter },
    });
  };

  const findRowBadges = (rowId) => wrapper.findByTestId(rowId).findAllComponents(GlBadge);
  const findCreatedBadges = () => findRowBadges('linked-items-created');
  const findToggleButton = () => wrapper.findComponentByTestId('linked-items-created-toggle');

  it('renders each row as a labelled list of badges', () => {
    createComponent();

    expect(wrapper.findAll('dt').wrappers.map((dt) => dt.text())).toEqual(['Source', 'Created']);
    expect(findCreatedBadges().at(0).text()).toBe('#2 Item 2');
    expect(findCreatedBadges().at(0).props('icon')).toBe('work-item-issue');
    expect(findCreatedBadges().at(0).attributes('href')).toBe('/items/2');
  });

  describe('when a badge with a route is clicked', () => {
    it('opens the route in the app', () => {
      createComponent();
      const event = { preventDefault: jest.fn() };

      findRowBadges('linked-items-source').at(0).vm.$emit('click', event);

      expect(event.preventDefault).toHaveBeenCalled();
      expect(mockRouter.push).toHaveBeenCalledWith(sourceRow.items[0].route);
    });
  });

  describe('when badges overflow the first row', () => {
    const mockLayout = ({ firstRowCount, badgeRight = 100, containerRight = 1000 }) => {
      const container = wrapper.findByTestId('linked-items-created').element;
      container.getBoundingClientRect = () => ({ right: containerRight });
      Array.from(container.children).forEach((child, index) => {
        Object.defineProperty(child, 'offsetTop', {
          value: index < firstRowCount ? 0 : 24,
          configurable: true,
        });
        // eslint-disable-next-line no-param-reassign
        child.getBoundingClientRect = () => ({ right: badgeRight });
      });
    };

    const triggerResize = async () => {
      getBinding(wrapper.findByTestId('linked-items-badges').element, 'gl-resize-observer').value();
      await waitForPromises();
    };

    beforeEach(async () => {
      createComponent();
      await waitForPromises();
      mockLayout({ firstRowCount: 1 });
      await triggerResize();
    });

    it('collapses the overflowing badges behind the toggle button', () => {
      const badges = findCreatedBadges();

      expect(findToggleButton().text()).toBe('+2 more');
      expect(findToggleButton().attributes('aria-expanded')).toBe('false');
      expect(badges.at(0).isVisible()).toBe(true);
      expect(badges.at(1).isVisible()).toBe(false);
      expect(badges.at(2).isVisible()).toBe(false);
    });

    describe('when the toggle button is clicked', () => {
      beforeEach(async () => {
        await findToggleButton().vm.$emit('click');
      });

      it('shows all badges behind a show less button', () => {
        const badges = findCreatedBadges();

        expect(badges.at(1).isVisible()).toBe(true);
        expect(badges.at(2).isVisible()).toBe(true);
        expect(findToggleButton().text()).toBe('Show less');
        expect(findToggleButton().attributes('aria-expanded')).toBe('true');
      });

      describe('when the toggle button is clicked again', () => {
        beforeEach(async () => {
          await findToggleButton().vm.$emit('click');
        });

        it('collapses the overflowing badges again', () => {
          expect(findCreatedBadges().at(1).isVisible()).toBe(false);
          expect(findToggleButton().text()).toBe('+2 more');
        });
      });

      describe('when a re-measure finds that all badges fit', () => {
        beforeEach(async () => {
          mockLayout({ firstRowCount: Infinity });
          await triggerResize();
        });

        it('removes the toggle button and keeps all badges visible', () => {
          expect(findCreatedBadges().at(2).isVisible()).toBe(true);
          expect(findToggleButton().exists()).toBe(false);
        });
      });
    });

    describe('when the last fitting badge leaves no room for the toggle button', () => {
      beforeEach(async () => {
        mockLayout({ firstRowCount: 2, badgeRight: 950 });
        await triggerResize();
      });

      it('hides the last fitting badge to make room', () => {
        expect(findToggleButton().text()).toBe('+2 more');
        expect(findCreatedBadges().at(1).isVisible()).toBe(false);
      });
    });

    describe('when the rows change', () => {
      it('re-measures them', async () => {
        expect(findToggleButton().text()).toBe('+2 more');

        mockLayout({ firstRowCount: Infinity });
        await wrapper.setProps({ rows: [sourceRow, { ...createdRow }] });
        await waitForPromises();

        expect(findToggleButton().exists()).toBe(false);
      });
    });
  });
});
