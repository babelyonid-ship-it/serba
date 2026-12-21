import VueApollo from 'vue-apollo';
import Vue, { nextTick } from 'vue';
import { GlSkeletonLoader, GlTab } from '@gitlab/ui';
import WorkspaceTab from 'ee/workspaces/common/components/workspace_tab.vue';
import WorkspaceTable from 'ee/workspaces/common/components/workspaces_list/workspaces_table.vue';
import WorkspaceEmptyState from 'ee/workspaces/common/components/workspaces_list/empty_state.vue';
import WorkspacesListPagination from 'ee/workspaces/common/components/workspaces_list/workspaces_list_pagination.vue';
import { populateWorkspacesWithProjectDetails } from 'ee/workspaces/common/services/utils';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import {
  USER_WORKSPACES_LIST_QUERY_RESULT,
  GET_PROJECTS_DETAILS_QUERY_RESULT,
} from '../../mock_data';

jest.mock('~/lib/logger');

Vue.use(VueApollo);

const MOCK_WORKSPACES = populateWorkspacesWithProjectDetails(
  USER_WORKSPACES_LIST_QUERY_RESULT.data.currentUser.workspaces.nodes,
  GET_PROJECTS_DETAILS_QUERY_RESULT.data.projects.nodes,
);

describe('workspaces/common/components/workspace_tab.vue', () => {
  let wrapper;
  const emptyStateSvgPath = '/placeholder.svg';

  const createWrapper = (props) => {
    wrapper = shallowMountExtended(WorkspaceTab, {
      provide: {
        emptyStateSvgPath,
      },
      propsData: {
        tabName: 'terminated',
        workspaces: MOCK_WORKSPACES,
        loading: false,
        pageInfo: {
          hasNextPage: false,
          hasPreviousPage: false,
        },
        ...props,
      },
    });
  };
  const findTab = () => wrapper.findComponent(GlTab);
  const findTable = () => wrapper.findComponent(WorkspaceTable);
  const findPagination = () => wrapper.findComponent(WorkspacesListPagination);
  const findLoader = () => wrapper.findComponent(GlSkeletonLoader);
  const findEmptyState = () => wrapper.findComponent(WorkspaceEmptyState);

  describe('when workspaces are being fetched', () => {
    beforeEach(() => {
      createWrapper({ loading: true });
    });

    it('shows loading state', () => {
      expect(findLoader().exists()).toBe(true);
    });
  });

  describe('when no workspaces are available', () => {
    beforeEach(() => {
      createWrapper({ workspaces: [] });
    });

    it('renders tab', () => {
      expect(findTab().exists()).toBe(true);
    });

    it('renders empty state', () => {
      const emptyState = findEmptyState();

      expect(emptyState.props()).toEqual({
        description: '',
        newWorkspacePath: '',
        title: 'No terminated workspaces',
      });
    });

    it('does not render table and pagination', () => {
      expect(findTable().exists()).toBe(false);
      expect(findPagination().exists()).toBe(false);
    });
  });

  describe('with workspaces', () => {
    beforeEach(() => {
      createWrapper({ workspaces: MOCK_WORKSPACES });
    });

    it('renders the tab', () => {
      expect(findTab().exists()).toBe(true);
    });

    it('renders table', () => {
      expect(findTable().exists()).toBe(true);
    });

    it('provides workspaces data to the workspaces table', () => {
      expect(findTable(wrapper).props('workspaces')).toEqual(MOCK_WORKSPACES);
    });

    it('renders pagination component', () => {
      expect(findPagination().exists()).toBe(true);
    });
  });

  describe('when pagination component emits events', () => {
    describe.each(['active', 'terminated'])('for %s tab', (tab) => {
      const pageVariables = {
        after: 'end',
        first: 10,
      };

      beforeEach(async () => {
        createWrapper({ tabName: tab });

        await waitForPromises();

        findPagination().vm.$emit('input', pageVariables);

        await waitForPromises();
      });

      it('emits on-pagination-input event with correct variables', () => {
        expect(wrapper.emitted('on-pagination-input')).toHaveLength(1);
        expect(wrapper.emitted('on-pagination-input')[0]).toEqual([
          { tab, paginationVariables: pageVariables },
        ]);
      });
    });

    describe('when update-failed event is emitted', () => {
      const mockError = 'Failed to stop workspace';

      beforeEach(async () => {
        createWrapper();

        await waitForPromises();
        findTable().vm.$emit('update-failed', { error: mockError });

        await nextTick();
      });

      it('emits error event with error message', () => {
        expect(wrapper.emitted('error')).toHaveLength(1);
        expect(wrapper.emitted('error')[0]).toEqual([mockError]);
      });
    });

    describe('when update-succeed event is emitted', () => {
      beforeEach(async () => {
        createWrapper();

        await waitForPromises();
        findTable().vm.$emit('update-succeed');

        await nextTick();
      });

      it('emits error event with empty string', () => {
        expect(wrapper.emitted('error')).toHaveLength(1);
        expect(wrapper.emitted('error')[0]).toEqual(['']);
      });
    });
  });
});
