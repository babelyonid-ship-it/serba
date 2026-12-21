import { orderBy } from 'lodash-es';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { shallowMount } from '@vue/test-utils';
import createMockApollo from 'helpers/mock_apollo_helper';
import BoardFilteredSearch from 'ee_else_ce/boards/components/board_filtered_search.vue';
import IssueBoardFilteredSpec from '~/boards/components/issue_board_filtered_search.vue';
import issueBoardFilters from 'ee_else_ce/boards/issue_board_filters';
import { mockTokens } from '../mock_data';

jest.mock('ee_else_ce/boards/issue_board_filters');

Vue.use(VueApollo);

describe('IssueBoardFilter', () => {
  let wrapper;

  const findBoardsFilteredSearch = () => wrapper.findComponent(BoardFilteredSearch);

  const createComponent = ({ isSignedIn = false } = {}) => {
    wrapper = shallowMount(IssueBoardFilteredSpec, {
      propsData: {
        boardId: 'gid://gitlab/Board/1',
        filters: {},
      },
      provide: {
        isSignedIn,
        releasesFetchPath: '/releases',
        fullPath: 'gitlab-org',
        isGroupBoard: true,
      },
      apolloProvider: createMockApollo([]),
    });
  };

  let fetchLabelsSpy;
  beforeEach(() => {
    fetchLabelsSpy = jest.fn();

    issueBoardFilters.mockReturnValue({
      fetchLabels: fetchLabelsSpy,
    });
  });

  describe('default', () => {
    beforeEach(() => {
      createComponent();
    });

    it('finds BoardFilteredSearch', () => {
      expect(findBoardsFilteredSearch().exists()).toBe(true);
    });

    describe('when set-filters is emitted', () => {
      beforeEach(() => {
        findBoardsFilteredSearch().vm.$emit('set-filters');
      });

      it('emits set-filters', () => {
        expect(wrapper.emitted('set-filters')).toHaveLength(1);
      });
    });

    describe('when submit-filters is emitted', () => {
      beforeEach(() => {
        findBoardsFilteredSearch().vm.$emit('submit-filters', { milestoneTitle: 'v1' });
      });

      it('emits submit-filters', () => {
        expect(wrapper.emitted('submit-filters')).toEqual([[{ milestoneTitle: 'v1' }]]);
      });
    });

    describe.each`
      isSignedIn
      ${true}
      ${false}
    `('when user sign in is $isSignedIn', ({ isSignedIn }) => {
      beforeEach(() => {
        createComponent({ isSignedIn });
      });

      it('passes the correct tokens to BoardFilteredSearch', () => {
        const tokens = mockTokens(fetchLabelsSpy, isSignedIn);

        expect(findBoardsFilteredSearch().props('tokens')).toEqual(orderBy(tokens, ['title']));
      });
    });
  });
});
