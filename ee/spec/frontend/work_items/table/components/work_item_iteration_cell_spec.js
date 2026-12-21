import { GlCollapsibleListbox } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import updateWorkItemMutation from '~/work_items/graphql/update_work_item.mutation.graphql';
import IssueIteration from 'ee/boards/components/issue_iteration.vue';
import { getIterationPeriod } from 'ee/iterations/utils';
import groupIterationsQuery from 'ee/sidebar/queries/group_iterations.query.graphql';
import projectIterationsQuery from 'ee/work_items/graphql/project_iterations.query.graphql';
import WorkItemIterationCell from 'ee/work_items/table/components/work_item_iteration_cell.vue';
import {
  buildIterationWidget,
  buildWorkItemNode,
  mockIteration,
} from 'jest/work_items/board/mock_data';
import { updateWorkItemMutationResponseFactory } from '../../mock_data';

Vue.use(VueApollo);

describe('WorkItemIterationCell', () => {
  let wrapper;
  let mutationHandler;
  let projectIterationsHandler;
  let groupIterationsHandler;
  let mockToast;

  const cadence = mockIteration.iterationCadence;
  const otherCadence = {
    __typename: 'IterationCadence',
    id: 'gid://gitlab/Iterations::Cadence/2',
    title: 'Cadence 2',
  };
  const sprint2 = {
    ...mockIteration,
    id: 'gid://gitlab/Iteration/2',
    title: 'Sprint 2',
    startDate: '2026-01-15',
    dueDate: '2026-01-28',
    webUrl: '/group/-/cadences/1/iterations/2',
  };
  const otherSprint = {
    ...mockIteration,
    id: 'gid://gitlab/Iteration/3',
    title: null,
    startDate: '2026-02-01',
    dueDate: '2026-02-14',
    webUrl: '/group/-/cadences/2/iterations/3',
    iterationCadence: otherCadence,
  };

  const iterationsResponse = {
    data: {
      namespace: {
        __typename: 'Project',
        id: 'gid://gitlab/Project/1',
        attributes: {
          __typename: 'IterationConnection',
          nodes: [mockIteration, sprint2, otherSprint].map((iteration) => ({
            ...iteration,
            state: 'opened',
          })),
        },
      },
    },
  };

  const itemWithIteration = buildWorkItemNode(1, {
    features: { __typename: 'WorkItemFeatures', iteration: buildIterationWidget() },
  });
  const itemWithoutIteration = buildWorkItemNode(2, {
    features: { __typename: 'WorkItemFeatures', iteration: buildIterationWidget(null) },
  });
  const itemWithoutWidget = buildWorkItemNode(3, {
    features: { __typename: 'WorkItemFeatures', iteration: null },
  });

  const findCell = () => wrapper.findByTestId('cell-iteration');
  const findIteration = () => wrapper.findComponent(IssueIteration);
  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findToggleIteration = () => wrapper.findByTestId('toggle-iteration');

  const createComponent = ({ item = itemWithIteration, isGroup = false } = {}) => {
    wrapper = mountExtended(WorkItemIterationCell, {
      apolloProvider: createMockApollo([
        [updateWorkItemMutation, mutationHandler],
        [projectIterationsQuery, projectIterationsHandler],
        [groupIterationsQuery, groupIterationsHandler],
      ]),
      propsData: { item },
      provide: { isGroup, rootPageFullPath: 'group/project' },
      mocks: { $toast: mockToast },
    });
  };

  const startEditing = async () => {
    await findCell().trigger('click');
    await waitForPromises();
  };

  const pickAndClose = async (selection) => {
    findListbox().vm.$emit('select', selection);
    await nextTick();
    findListbox().vm.$emit('hidden');
    await waitForPromises();
  };

  beforeEach(() => {
    mutationHandler = jest.fn().mockResolvedValue(updateWorkItemMutationResponseFactory());
    projectIterationsHandler = jest.fn().mockResolvedValue(iterationsResponse);
    groupIterationsHandler = jest.fn().mockResolvedValue(iterationsResponse);
    mockToast = { show: jest.fn() };
  });

  describe('display', () => {
    it('shows the iteration', () => {
      createComponent();

      expect(findIteration().props('iteration')).toEqual(mockIteration);
      expect(findListbox().exists()).toBe(false);
    });

    it('does not fetch iterations before editing', () => {
      createComponent();

      expect(projectIterationsHandler).not.toHaveBeenCalled();
    });

    describe('when the item has no iteration', () => {
      beforeEach(() => {
        createComponent({ item: itemWithoutIteration });
      });

      it('shows nothing', () => {
        expect(findIteration().exists()).toBe(false);
      });
    });
  });

  describe('when the item type has no iteration widget', () => {
    beforeEach(async () => {
      createComponent({ item: itemWithoutWidget });
      await startEditing();
    });

    it('does not enter edit mode', () => {
      expect(findListbox().exists()).toBe(false);
    });
  });

  describe('editing', () => {
    beforeEach(async () => {
      createComponent();
      await startEditing();
    });

    it('opens a single-select listbox', () => {
      expect(findListbox().props()).toMatchObject({
        multiple: false,
        searchable: true,
        headerText: 'Select iteration',
        resetButtonLabel: 'Clear',
        selected: mockIteration.id,
      });
    });

    it('shows the current iteration period in the toggle', () => {
      expect(findToggleIteration().text()).toBe(getIterationPeriod(mockIteration));
    });

    it('fetches open iterations of the project', () => {
      expect(projectIterationsHandler).toHaveBeenCalledWith({
        fullPath: 'group/project',
        title: '',
        state: 'opened',
      });
      expect(groupIterationsHandler).not.toHaveBeenCalled();
    });

    it('lists the current iteration first, then the others by cadence', () => {
      const items = findListbox().props('items');

      expect(items.map(({ text }) => text)).toEqual([
        'Selected',
        cadence.title,
        otherCadence.title,
      ]);
      expect(items[0].options.map(({ value }) => value)).toEqual([mockIteration.id]);
      expect(items[1].options.map(({ value }) => value)).toEqual([sprint2.id]);
      expect(items[2].options.map(({ value }) => value)).toEqual([otherSprint.id]);
    });

    describe('when searching', () => {
      beforeEach(async () => {
        findListbox().vm.$emit('search', 'Sprint');
        await waitForPromises();
      });

      it('quotes the search term', () => {
        expect(projectIterationsHandler).toHaveBeenCalledWith({
          fullPath: 'group/project',
          title: '"Sprint"',
          state: 'opened',
        });
      });
    });
  });

  describe('when the iterations fail to load', () => {
    beforeEach(async () => {
      projectIterationsHandler = jest.fn().mockRejectedValue(new Error('Network error'));
      createComponent();
      await startEditing();
    });

    it('shows a toast', () => {
      expect(mockToast.show).toHaveBeenCalledWith(
        'Something went wrong when fetching iterations. Please try again.',
      );
    });
  });

  describe('in a group', () => {
    beforeEach(async () => {
      createComponent({ isGroup: true });
      await startEditing();
    });

    it('fetches the iterations of the group', () => {
      expect(groupIterationsHandler).toHaveBeenCalledWith({
        fullPath: 'group/project',
        title: '',
        state: 'opened',
      });
      expect(projectIterationsHandler).not.toHaveBeenCalled();
    });
  });

  describe('saving', () => {
    describe('when an iteration is picked', () => {
      beforeEach(async () => {
        createComponent();
        await startEditing();
        await pickAndClose(otherSprint.id);
      });

      it('saves the picked iteration', () => {
        expect(mutationHandler).toHaveBeenCalledWith({
          input: { id: itemWithIteration.id, iterationWidget: { iterationId: otherSprint.id } },
        });
      });

      it('does not show an error', () => {
        expect(mockToast.show).not.toHaveBeenCalled();
      });

      it('leaves edit mode', () => {
        expect(findListbox().exists()).toBe(false);
      });
    });

    describe('when the item has no iteration', () => {
      beforeEach(async () => {
        createComponent({ item: itemWithoutIteration });
        await startEditing();
      });

      it('sets the picked iteration', async () => {
        await pickAndClose(sprint2.id);

        expect(mutationHandler).toHaveBeenCalledWith({
          input: { id: itemWithoutIteration.id, iterationWidget: { iterationId: sprint2.id } },
        });
        expect(mockToast.show).not.toHaveBeenCalled();
      });

      describe('and the listbox closes without a pick', () => {
        beforeEach(async () => {
          findListbox().vm.$emit('hidden');
          await waitForPromises();
        });

        it('does not save', () => {
          expect(mutationHandler).not.toHaveBeenCalled();
        });
      });
    });

    describe('when the selection is cleared', () => {
      beforeEach(async () => {
        createComponent();
        await startEditing();

        findListbox().vm.$emit('reset');
        await nextTick();
        findListbox().vm.$emit('hidden');
        await waitForPromises();
      });

      it('removes the iteration', () => {
        expect(mutationHandler).toHaveBeenCalledWith({
          input: { id: itemWithIteration.id, iterationWidget: { iterationId: null } },
        });
        expect(mockToast.show).not.toHaveBeenCalled();
      });
    });

    describe('when the iteration is unchanged', () => {
      beforeEach(async () => {
        createComponent();
        await startEditing();
        await pickAndClose(mockIteration.id);
      });

      it('does not save', () => {
        expect(mutationHandler).not.toHaveBeenCalled();
      });

      it('leaves edit mode', () => {
        expect(findListbox().exists()).toBe(false);
      });
    });

    describe.each`
      case                    | handler
      ${'returns errors'}     | ${() => jest.fn().mockResolvedValue({ data: { workItemUpdate: { workItem: null, errors: ['Error'] } } })}
      ${'fails with a throw'} | ${() => jest.fn().mockRejectedValue(new Error('Network error'))}
    `('when the mutation $case', ({ handler }) => {
      beforeEach(async () => {
        mutationHandler = handler();
        createComponent();
        await startEditing();
        await pickAndClose(sprint2.id);
      });

      it('shows a toast', () => {
        expect(mockToast.show).toHaveBeenCalledWith(
          'Something went wrong while updating the iteration.',
        );
      });

      it('leaves edit mode', () => {
        expect(findListbox().exists()).toBe(false);
      });
    });
  });
});
