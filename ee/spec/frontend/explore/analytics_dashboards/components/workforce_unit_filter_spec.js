import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import WorkforceUnitFilter from 'ee/explore/analytics_dashboards/components/workforce_unit_filter.vue';
import getWorkforceHierarchiesQuery from 'ee/explore/analytics_dashboards/graphql/workforce_hierarchies.query.graphql';
import getWorkforceUnitsByIdQuery from 'ee/explore/analytics_dashboards/graphql/workforce_units_by_id.query.graphql';
import WorkforceUnitPicker from 'ee/explore/analytics_dashboards/components/workforce_unit_picker.vue';
import * as Sentry from '~/sentry/sentry_browser_wrapper';

Vue.use(VueApollo);

jest.mock('~/sentry/sentry_browser_wrapper');

const unitGid = (id) => `gid://gitlab/Workforce::Unit/${id}`;
const unit = (id, name, parentId = null) => ({
  __typename: 'WorkforceUnit',
  id: unitGid(id),
  name,
  parentId: parentId && unitGid(parentId),
});
const hierarchy = ({ id = 1, units, hasNextPage = false } = {}) => ({
  __typename: 'WorkforceHierarchy',
  id: `gid://gitlab/Workforce::Hierarchy/${id}`,
  units: {
    __typename: 'WorkforceUnitConnection',
    nodes: units,
    pageInfo: {
      __typename: 'PageInfo',
      hasNextPage,
      endCursor: hasNextPage ? `cursor-${units.at(-1).id}` : null,
    },
  },
});
const response = (nodes, { hasNextPage = false } = {}) => ({
  data: {
    workforceHierarchies: {
      edges: nodes.map(({ id }) => ({ __typename: 'WorkforceHierarchyEdge', cursor: `h-${id}` })),
      pageInfo: {
        __typename: 'PageInfo',
        hasNextPage,
        endCursor: hasNextPage ? `h-${nodes.at(-1).id}` : null,
      },
      nodes,
    },
  },
});
const hierarchyCursor = (id) => `h-gid://gitlab/Workforce::Hierarchy/${id}`;
// The answer to the lookup by ID: each hierarchy with the units it has among the IDs asked for.
const lookupResponse = (unitsByHierarchy, { endCursor = null } = {}) => ({
  data: {
    workforceHierarchies: {
      pageInfo: { __typename: 'PageInfo', hasNextPage: Boolean(endCursor), endCursor },
      nodes: unitsByHierarchy.map((nodes, index) => ({
        __typename: 'WorkforceHierarchy',
        id: `gid://gitlab/Workforce::Hierarchy/${index + 1}`,
        units: { __typename: 'WorkforceUnitConnection', nodes },
      })),
    },
  },
});
const plain = ({ id, name, parentId }) => ({ id, name, parentId });

describe('WorkforceUnitFilter', () => {
  let wrapper;
  let mockApollo;

  const createComponent = ({ handler, lookupHandler = jest.fn(), props = {} } = {}) => {
    mockApollo = createControlledMockApollo([
      [getWorkforceHierarchiesQuery, handler],
      [getWorkforceUnitsByIdQuery, lookupHandler],
    ]);
    wrapper = shallowMountExtended(WorkforceUnitFilter, {
      apolloProvider: mockApollo.apolloProvider,
      propsData: props,
    });
  };
  const createLoadedComponent = (options) => {
    createComponent(options);

    return mockApollo.resolveAll();
  };

  const findFilter = () => wrapper.findComponent(WorkforceUnitPicker);
  const listedIds = () => wrapper.emitted('loaded')[0][0].map(({ id }) => id);
  const range = (count) => Array.from({ length: count }, (_, index) => unitGid(index + 1));

  const units = [unit(1, 'Engineering'), unit(3, 'Platform', 1), unit(2, 'Sales')];

  describe('while loading with no unit selected', () => {
    beforeEach(() => {
      createComponent({ handler: jest.fn().mockResolvedValue(response([])) });
    });

    it('renders nothing, without reporting availability', () => {
      expect(findFilter().exists()).toBe(false);
      expect(wrapper.emitted('ready')).toBeUndefined();
    });
  });

  describe('with the units of a previous load', () => {
    const preloaded = [{ id: unitGid(1), name: 'Engineering', parentId: null }];

    let handler;
    let lookupHandler;

    beforeEach(() => {
      handler = jest.fn().mockResolvedValue(response([]));
      lookupHandler = jest.fn().mockResolvedValue(lookupResponse([preloaded]));
    });

    describe('and no selection', () => {
      beforeEach(async () => {
        createComponent({ handler, lookupHandler, props: { preloaded } });
        await waitForPromises();
      });

      it('does not query', () => {
        expect(handler).not.toHaveBeenCalled();
        expect(lookupHandler).not.toHaveBeenCalled();
      });

      it('shows the units without a loading state', () => {
        expect(findFilter().props()).toMatchObject({ loading: false, items: preloaded });
      });

      it('reports it available, without handing the units over again', () => {
        expect(wrapper.emitted('ready')).toEqual([[true, []]]);
        expect(wrapper.emitted('loaded')).toBeUndefined();
      });
    });

    describe('and a selection', () => {
      beforeEach(() => {
        createComponent({ handler, lookupHandler, props: { preloaded, value: [unitGid(1)] } });

        return waitForPromises();
      });

      it('looks up the selection only', () => {
        expect(handler).not.toHaveBeenCalled();
        expect(lookupHandler).toHaveBeenCalledTimes(1);
      });

      it('keeps the filter loading until the selection is looked up, so it takes no pick', async () => {
        expect(findFilter().props()).toMatchObject({ loading: true, items: preloaded });

        await mockApollo.resolveAll();

        expect(findFilter().props()).toMatchObject({ loading: false, items: preloaded });
      });

      it('reports the units found', async () => {
        await mockApollo.resolveAll();

        expect(wrapper.emitted('ready')).toEqual([[true, preloaded]]);
      });

      it('renders nothing after a failed lookup', async () => {
        await mockApollo.rejectQuery(getWorkforceUnitsByIdQuery, new Error('boom'));

        expect(findFilter().exists()).toBe(false);
      });
    });
  });

  describe('when a unit is selected', () => {
    beforeEach(() => {
      createComponent({
        handler: jest.fn().mockResolvedValue(response([])),
        props: { value: [unitGid(1)] },
      });
    });

    it('renders a loading filter while loading', () => {
      expect(findFilter().props()).toMatchObject({ loading: true, items: [] });
    });
  });

  describe('when the user has no hierarchy', () => {
    beforeEach(async () => {
      await createLoadedComponent({ handler: jest.fn().mockResolvedValue(response([])) });
    });

    it('renders nothing and reports it unavailable', () => {
      expect(findFilter().exists()).toBe(false);
      expect(wrapper.emitted('ready')).toEqual([[false, []]]);
    });
  });

  describe('when the query fails', () => {
    const error = new Error('boom');

    beforeEach(() => {
      createComponent({ handler: jest.fn() });

      return mockApollo.rejectQuery(getWorkforceHierarchiesQuery, error);
    });

    it('renders nothing and does not report it unavailable', () => {
      expect(findFilter().exists()).toBe(false);
      expect(wrapper.emitted('ready')).toBeUndefined();
    });

    it('reports the error to Sentry and emits it', () => {
      expect(Sentry.captureException).toHaveBeenCalledWith(error);
      expect(wrapper.emitted('error')).toEqual([[error, false]]);
    });
  });

  describe('with a selection', () => {
    const selection = [unitGid(3), unitGid(99)];
    const found = [plain(units[1])];
    const listed = units.map((item) => plain(item));
    let handler;
    let lookupHandler;

    const createWithSelection = (lookup = lookupResponse([[units[1]]])) => {
      handler = jest.fn().mockResolvedValue(response([hierarchy({ units })]));
      lookupHandler = jest.fn().mockResolvedValue(lookup);
      createComponent({ handler, lookupHandler, props: { value: selection } });

      return waitForPromises();
    };
    const resolveLookup = () => mockApollo.resolveQuery(getWorkforceUnitsByIdQuery);
    const resolveList = () => mockApollo.resolveQuery(getWorkforceHierarchiesQuery);

    it('looks it up by ID alongside the list of units', async () => {
      await createWithSelection();

      expect(lookupHandler).toHaveBeenCalledWith({ ids: selection, hierarchiesAfter: null });
      expect(handler).toHaveBeenCalledWith({});
    });

    describe('once it is looked up', () => {
      beforeEach(async () => {
        await createWithSelection();
        await resolveLookup();
      });

      it('reports the units found, before the list of units loads', () => {
        expect(wrapper.emitted('ready')).toEqual([[true, found]]);
        expect(wrapper.emitted('loaded')).toBeUndefined();
      });

      it('shows them in a filter that is still loading', () => {
        expect(findFilter().props()).toMatchObject({ loading: true, items: found });
      });

      it('lists every unit once the list loads, without reporting again', async () => {
        await resolveList();

        expect(findFilter().props()).toMatchObject({ loading: false, items: listed });
        expect(wrapper.emitted('ready')).toHaveLength(1);
        expect(wrapper.emitted('loaded')).toEqual([[listed]]);
      });

      describe('with a list of units that then fails to load', () => {
        const error = new Error('boom');

        beforeEach(() => mockApollo.rejectQuery(getWorkforceHierarchiesQuery, error));

        it('keeps showing the selection', () => {
          expect(findFilter().props()).toMatchObject({ loading: false, items: found });
        });

        it('reports the error as one that came after the selection was checked', () => {
          expect(Sentry.captureException).toHaveBeenCalledWith(error);
          expect(wrapper.emitted('error')).toEqual([[error, true]]);
        });
      });
    });

    describe('with the list of units loaded first', () => {
      beforeEach(async () => {
        await createWithSelection();
        await resolveList();
      });

      it('does not report yet', () => {
        expect(wrapper.emitted('ready')).toBeUndefined();
        expect(wrapper.emitted('loaded')).toBeUndefined();
      });

      it('reports once the selection is looked up', async () => {
        await resolveLookup();

        expect(wrapper.emitted('ready')).toEqual([[true, found]]);
        expect(wrapper.emitted('loaded')).toEqual([[listed]]);
        expect(findFilter().props()).toMatchObject({ loading: false, items: listed });
      });
    });

    describe('with a unit that the list of units lacks', () => {
      const far = unit(50, 'Far away', 40);

      beforeEach(async () => {
        await createWithSelection(lookupResponse([[far]]));
        await mockApollo.resolveAll();
      });

      it('adds it to the units shown', () => {
        expect(findFilter().props('items')).toEqual([...listed, plain(far)]);
      });

      it('leaves it out of the units handed over for a remount', () => {
        expect(wrapper.emitted('loaded')).toEqual([[listed]]);
      });
    });

    describe('with no unit the user can read', () => {
      beforeEach(async () => {
        await createWithSelection(lookupResponse([[]]));
        await resolveLookup();
      });

      it('reports it available with no units', () => {
        expect(wrapper.emitted('ready')).toEqual([[true, []]]);
      });

      it('stays in place while the list loads, after the selection is dropped', async () => {
        await wrapper.setProps({ value: [] });

        expect(findFilter().props()).toMatchObject({ loading: true, items: [] });
      });
    });

    it('reports it unavailable for a user with no hierarchy', async () => {
      await createWithSelection(lookupResponse([]));
      await resolveLookup();

      expect(wrapper.emitted('ready')).toEqual([[false, []]]);
    });

    describe('with a failed lookup', () => {
      const error = new Error('boom');

      beforeEach(async () => {
        await createWithSelection();
        await mockApollo.rejectQuery(getWorkforceUnitsByIdQuery, error);
      });

      it('reports the error to Sentry and emits it, without reporting availability', () => {
        expect(Sentry.captureException).toHaveBeenCalledWith(error);
        expect(wrapper.emitted('error')).toEqual([[error, false]]);
        expect(wrapper.emitted('ready')).toBeUndefined();
      });

      it('renders nothing, even once the list of units loads', async () => {
        expect(findFilter().exists()).toBe(false);

        await resolveList();

        expect(findFilter().exists()).toBe(false);
        expect(wrapper.emitted('loaded')).toBeUndefined();
      });
    });

    describe('with a list that fails before the lookup returns', () => {
      const error = new Error('boom');

      beforeEach(async () => {
        await createWithSelection();
        await mockApollo.rejectQuery(getWorkforceHierarchiesQuery, error);
      });

      it('does not report the error yet', () => {
        expect(wrapper.emitted('error')).toBeUndefined();
      });

      it('reports the selection as well once it is looked up', async () => {
        await resolveLookup();

        expect(wrapper.emitted('ready')).toEqual([[true, found]]);
        expect(wrapper.emitted('error')).toEqual([[error, true]]);
      });
    });

    describe('with units in several hierarchies', () => {
      const two = [unit(3, 'Platform', 1), unit(99, 'Research')];
      const lookedUp = () => wrapper.emitted('ready')[0][1].map(({ id }) => id);

      const createWithPages = async (...pages) => {
        handler = jest.fn().mockResolvedValue(response([]));
        lookupHandler = jest.fn();
        pages.forEach((page) => lookupHandler.mockResolvedValueOnce(page));
        createComponent({ handler, lookupHandler, props: { value: selection } });
        await mockApollo.resolveAll();
      };

      it('collects the units of every hierarchy on a page', async () => {
        await createWithPages(lookupResponse([[two[0]], [two[1]]]));

        expect(lookedUp()).toEqual(selection);
      });

      it('loads the next page of hierarchies until every unit is found', async () => {
        await createWithPages(
          lookupResponse([[two[0]]], { endCursor: 'lookup-1' }),
          lookupResponse([[two[1]]], { endCursor: 'lookup-2' }),
        );

        expect(lookupHandler).toHaveBeenCalledTimes(2);
        expect(lookupHandler).toHaveBeenNthCalledWith(2, {
          ids: selection,
          hierarchiesAfter: 'lookup-1',
        });
        expect(lookedUp()).toEqual(selection);
      });

      describe('when the cursor does not advance', () => {
        beforeEach(async () => {
          const stuck = lookupResponse([[two[0]]], { endCursor: 'lookup-1' });
          await createWithPages(stuck, stuck, stuck);
        });

        it('stops', () => {
          expect(lookupHandler).toHaveBeenCalledTimes(2);
          expect(lookedUp()).toEqual([unitGid(3)]);
        });
      });

      it('stops after 10 pages and reports it', async () => {
        let page = 0;
        handler = jest.fn().mockResolvedValue(response([]));
        lookupHandler = jest.fn().mockImplementation(() => {
          page += 1;

          return Promise.resolve(lookupResponse([[]], { endCursor: `lookup-${page}` }));
        });
        createComponent({ handler, lookupHandler, props: { value: selection } });
        await mockApollo.resolveAll();

        expect(lookupHandler).toHaveBeenCalledTimes(10);
        expect(Sentry.captureException).toHaveBeenCalledWith(
          new Error('Workforce hierarchies span more than 10 pages'),
        );
        expect(wrapper.emitted('ready')).toEqual([[true, []]]);
      });
    });

    it('asks for each ID once, and for no more than 1,000', async () => {
      handler = jest.fn().mockResolvedValue(response([]));
      lookupHandler = jest.fn().mockResolvedValue(lookupResponse([]));
      createComponent({ handler, lookupHandler, props: { value: [unitGid(1), ...range(1001)] } });
      await mockApollo.resolveAll();

      expect(lookupHandler).toHaveBeenCalledWith({ ids: range(1000), hierarchiesAfter: null });
    });
  });

  describe('with a hierarchy', () => {
    beforeEach(() =>
      createLoadedComponent({
        handler: jest.fn().mockResolvedValue(response([hierarchy({ units })])),
        lookupHandler: jest.fn().mockResolvedValue(lookupResponse([[units[0]]])),
        props: { value: [unitGid(1)] },
      }),
    );

    it('passes the units as a flat list', () => {
      expect(findFilter().props()).toMatchObject({
        loading: false,
        items: [
          { id: unitGid(1), name: 'Engineering', parentId: null },
          { id: unitGid(3), name: 'Platform', parentId: unitGid(1) },
          { id: unitGid(2), name: 'Sales', parentId: null },
        ],
      });
      expect(
        findFilter()
          .props('items')
          .map((item) => Object.keys(item)),
      ).toEqual(Array(3).fill(['id', 'name', 'parentId']));
    });

    it('passes the selected unit GIDs', () => {
      expect(findFilter().props('value')).toEqual([unitGid(1)]);
    });

    it('reports it available with the selected units', () => {
      expect(wrapper.emitted('ready')).toEqual([[true, [plain(units[0])]]]);
    });

    it('hands over the units listed, for a later remount', () => {
      expect(listedIds()).toEqual([unitGid(1), unitGid(3), unitGid(2)]);
    });

    it('emits the selected unit GIDs', () => {
      findFilter().vm.$emit('input', [unitGid(2)]);

      expect(wrapper.emitted('input')).toEqual([[[unitGid(2)]]]);
    });
  });

  describe('with several hierarchies', () => {
    it('merges their units into one list', async () => {
      await createLoadedComponent({
        handler: jest
          .fn()
          .mockResolvedValue(
            response([
              hierarchy({ id: 1, units: [unit(1, 'Alpha')] }),
              hierarchy({ id: 2, units: [unit(2, 'Beta')] }),
            ]),
          ),
      });

      expect(
        findFilter()
          .props('items')
          .map(({ name }) => name),
      ).toEqual(['Alpha', 'Beta']);
    });
  });

  describe('with more hierarchies than one page holds', () => {
    const names = () =>
      findFilter()
        .props('items')
        .map(({ name }) => name);

    it('loads the next page of hierarchies with its cursor', async () => {
      const handler = jest
        .fn()
        .mockResolvedValueOnce(
          response([hierarchy({ id: 1, units: [unit(1, 'Alpha')] })], { hasNextPage: true }),
        )
        .mockResolvedValueOnce(response([hierarchy({ id: 2, units: [unit(2, 'Beta')] })]));
      await createLoadedComponent({ handler });

      expect(handler).toHaveBeenCalledTimes(2);
      expect(handler).toHaveBeenNthCalledWith(2, { hierarchiesAfter: hierarchyCursor(1) });
      expect(names()).toEqual(['Alpha', 'Beta']);
    });

    it('pages the units of a hierarchy on a later page from the page cursor', async () => {
      const handler = jest
        .fn()
        .mockResolvedValueOnce(
          response([hierarchy({ id: 1, units: [unit(1, 'Alpha')] })], { hasNextPage: true }),
        )
        .mockResolvedValueOnce(
          response([hierarchy({ id: 2, units: [unit(2, 'Beta')], hasNextPage: true })]),
        )
        .mockResolvedValueOnce(response([hierarchy({ id: 2, units: [unit(3, 'Gamma', 2)] })]));
      await createLoadedComponent({ handler });

      expect(handler).toHaveBeenNthCalledWith(3, {
        hierarchiesFirst: 1,
        hierarchiesAfter: hierarchyCursor(1),
        unitsAfter: `cursor-${unitGid(2)}`,
      });
      expect(names()).toEqual(['Alpha', 'Beta', 'Gamma']);
    });

    describe('when the cursor does not advance', () => {
      let handler;

      beforeEach(async () => {
        const stuck = response([hierarchy({ units: [unit(1, 'Alpha')] })], { hasNextPage: true });
        handler = jest.fn().mockResolvedValue(stuck);
        await createLoadedComponent({ handler });
      });

      it('stops', () => {
        expect(handler).toHaveBeenCalledTimes(2);
        expect(names()).toEqual(['Alpha']);
        expect(wrapper.emitted('ready')).toEqual([[true, []]]);
        expect(listedIds()).toEqual([unitGid(1)]);
      });
    });

    it('stops after 10 pages and reports it', async () => {
      let page = 0;
      const handler = jest.fn().mockImplementation(() => {
        page += 1;
        return Promise.resolve(
          response([hierarchy({ id: page, units: [unit(page, `Unit ${page}`)] })], {
            hasNextPage: true,
          }),
        );
      });
      await createLoadedComponent({ handler });

      expect(handler).toHaveBeenCalledTimes(10);
      expect(names()).toHaveLength(10);
      expect(Sentry.captureException).toHaveBeenCalledWith(
        new Error('Workforce hierarchies span more than 10 pages'),
      );
      expect(listedIds()).toEqual(range(10));
    });
  });

  describe('once unmounted while the units load', () => {
    let handler;

    const createAndUnmount = async (pageResponse) => {
      let page = 0;
      handler = jest.fn().mockImplementation(() => {
        page += 1;
        return Promise.resolve(pageResponse(page));
      });
      createComponent({ handler });
      await waitForPromises();

      wrapper.destroy();
    };

    describe('with more pages of units in a hierarchy', () => {
      beforeEach(async () => {
        await createAndUnmount((page) =>
          response([hierarchy({ units: [unit(page, `Unit ${page}`)], hasNextPage: true })]),
        );
        await mockApollo.resolveAll();
      });

      it('requests no further page', () => {
        expect(handler).toHaveBeenCalledTimes(1);
      });
    });

    describe('with more pages of hierarchies', () => {
      beforeEach(async () => {
        await createAndUnmount((page) =>
          response([hierarchy({ id: page, units: [unit(page, `Unit ${page}`)] })], {
            hasNextPage: true,
          }),
        );
        await mockApollo.resolveAll();
      });

      it('requests no further page', () => {
        expect(handler).toHaveBeenCalledTimes(1);
      });
    });

    describe('with a list of units that then fails to load', () => {
      beforeEach(async () => {
        await createAndUnmount(() => response([]));
        await mockApollo.rejectQuery(getWorkforceHierarchiesQuery, new Error('boom'));
      });

      it('does not report the error', () => {
        expect(Sentry.captureException).not.toHaveBeenCalled();
      });
    });
  });

  describe('pagination', () => {
    it('loads every page of a hierarchy', async () => {
      const handler = jest
        .fn()
        .mockResolvedValueOnce(
          response([hierarchy({ units: [unit(1, 'First')], hasNextPage: true })]),
        )
        .mockResolvedValueOnce(response([hierarchy({ units: [unit(2, 'Second', 1)] })]));
      await createLoadedComponent({ handler });

      expect(handler).toHaveBeenCalledTimes(2);
      expect(handler).toHaveBeenNthCalledWith(1, {});
      expect(handler).toHaveBeenNthCalledWith(2, {
        hierarchiesFirst: 1,
        hierarchiesAfter: null,
        unitsAfter: `cursor-${unitGid(1)}`,
      });
      expect(findFilter().props('items')).toEqual([
        plain({ id: unitGid(1), name: 'First', parentId: null }),
        plain({ id: unitGid(2), name: 'Second', parentId: unitGid(1) }),
      ]);
    });

    it('requests only the hierarchy with more pages, with its own cursor', async () => {
      const first = response([
        hierarchy({ id: 1, units: [unit(1, 'A1')] }),
        hierarchy({ id: 2, units: [unit(5, 'B1')], hasNextPage: true }),
      ]);
      const handler = jest
        .fn()
        .mockResolvedValueOnce(first)
        .mockResolvedValueOnce(response([hierarchy({ id: 2, units: [unit(7, 'B2')] })]));
      await createLoadedComponent({ handler });

      expect(handler).toHaveBeenCalledTimes(2);
      expect(handler).toHaveBeenNthCalledWith(2, {
        hierarchiesFirst: 1,
        hierarchiesAfter: first.data.workforceHierarchies.edges[0].cursor,
        unitsAfter: `cursor-${unitGid(5)}`,
      });
      expect(
        findFilter()
          .props('items')
          .map(({ name }) => name),
      ).toEqual(['A1', 'B1', 'B2']);
    });

    describe('when a later page returns a different hierarchy', () => {
      beforeEach(async () => {
        const handler = jest
          .fn()
          .mockResolvedValueOnce(
            response([hierarchy({ id: 1, units: [unit(1, 'First')], hasNextPage: true })]),
          )
          .mockResolvedValueOnce(response([hierarchy({ id: 2, units: [unit(9, 'Other')] })]));
        await createLoadedComponent({ handler });
      });

      it('stops', () => {
        expect(
          findFilter()
            .props('items')
            .map(({ name }) => name),
        ).toEqual(['First']);
      });
    });

    describe('when the cursor does not advance', () => {
      let handler;

      beforeEach(async () => {
        const stuck = response([hierarchy({ units: [unit(1, 'First')], hasNextPage: true })]);
        handler = jest.fn().mockResolvedValue(stuck);
        await createLoadedComponent({ handler });
      });

      it('stops', () => {
        expect(handler).toHaveBeenCalledTimes(2);
        expect(wrapper.emitted('ready')).toEqual([[true, []]]);
        expect(listedIds()).toEqual([unitGid(1)]);
      });
    });

    it('stops after 20 pages and reports it', async () => {
      let page = 0;
      const handler = jest.fn().mockImplementation(() => {
        page += 1;
        return Promise.resolve(
          response([hierarchy({ units: [unit(page, `Unit ${page}`)], hasNextPage: true })]),
        );
      });
      await createLoadedComponent({ handler });

      expect(handler).toHaveBeenCalledTimes(20);
      expect(findFilter().props('items')).toHaveLength(20);
      expect(Sentry.captureException).toHaveBeenCalledWith(
        new Error('Workforce hierarchy gid://gitlab/Workforce::Hierarchy/1 has too many units'),
      );
      expect(listedIds()).toEqual(range(20));
    });
  });
});
