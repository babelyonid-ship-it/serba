import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { visitUrl } from '~/lib/utils/url_utility';
import waitForPromises from 'helpers/wait_for_promises';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { mockWorkItemTypesConfigurationBoardsResponse } from 'jest/work_items/mock_data';
import BoardCard from '~/boards/components/board_card.vue';
import BoardCardInner from '~/boards/components/board_card_inner.vue';
import activeBoardItemQuery from '~/boards/graphql/client/active_board_item.query.graphql';
import isShowingLabelsQuery from '~/graphql_shared/client/is_showing_labels.query.graphql';
import workItemTypesConfigurationQuery from '~/work_items/graphql/work_item_types_configuration.query.graphql';
import { DEFAULT_EPIC_COLORS } from '~/work_items/constants';
import { mockLabelList, mockIssue, mockEpic } from '../mock_data';

jest.mock('~/lib/utils/url_utility');

describe('Board card', () => {
  let wrapper;

  const findBoardCardButton = () => wrapper.find('a.board-card-button');

  Vue.use(VueApollo);

  const mockSetActiveBoardItemResolver = jest.fn();
  const defaultWorkItemTypesConfigurationHandler = jest
    .fn()
    .mockResolvedValue(mockWorkItemTypesConfigurationBoardsResponse);

  const { apolloProvider: mockApollo, resolveQuery } = createControlledMockApollo(
    [[workItemTypesConfigurationQuery, defaultWorkItemTypesConfigurationHandler]],
    {
      Mutation: { setActiveBoardItem: mockSetActiveBoardItemResolver },
    },
  );

  // this particular mount component needs to be used after the root beforeEach because it depends on list being initialized
  const mountComponent = ({
    stubs = { BoardCardInner },
    item = mockIssue,
    activeBoardItem = {},
    isEpicBoard = false,
    mountOptions = {},
  } = {}) => {
    mockApollo.clients.defaultClient.cache.writeQuery({
      query: isShowingLabelsQuery,
      data: {
        isShowingLabels: true,
      },
    });
    mockApollo.clients.defaultClient.cache.writeQuery({
      query: activeBoardItemQuery,
      data: {
        activeBoardItem: { ...activeBoardItem, listId: 'gid://gitlab/List/1' },
      },
    });

    wrapper = shallowMountExtended(BoardCard, {
      apolloProvider: mockApollo,
      stubs: {
        ...stubs,
        BoardCardInner,
      },
      propsData: {
        list: mockLabelList,
        item,
        index: 0,
      },
      provide: {
        groupId: null,
        fullPath: 'full-path',
        rootPath: '/',
        scopedLabelsAvailable: false,
        isIssueBoard: !isEpicBoard,
        isEpicBoard,
        issuableType: isEpicBoard ? 'epic' : 'issue',
        isGroupBoard: true,
        disabled: false,
        allowSubEpics: false,
      },
      ...mountOptions,
    });
  };

  const selectCard = async () => {
    findBoardCardButton().trigger('click');
    await nextTick();
  };

  beforeEach(() => {
    window.gon = { features: {} };
  });

  describe('accessible label for outer link', () => {
    it('adds the issue id to link title correctly', async () => {
      mountComponent({
        item: {
          ...mockIssue,
          iid: '1',
          title: 'Accessible label test',
        },
      });
      await resolveQuery(workItemTypesConfigurationQuery);
      const accessibleLinkLabel = findBoardCardButton().attributes()['aria-label'];

      expect(accessibleLinkLabel).toEqual('Issue number 1: Accessible label test');
    });
  });

  it('should not highlight the card by default', () => {
    mountComponent();

    expect(wrapper.classes()).not.toContain('is-active');
  });

  describe('when selected', () => {
    beforeEach(async () => {
      mountComponent({ activeBoardItem: { ...mockIssue, listId: 'gid://gitlab/List/1' } });
      await waitForPromises();
    });

    it('should highlight the card with a correct style', () => {
      expect(wrapper.classes()).toContain('is-active');
    });
  });

  it('render card with unique id', () => {
    mountComponent();

    expect(findBoardCardButton().attributes().id).toBe(
      `listItem-${mockIssue.referencePath.split('#')[0]}/${getIdFromGraphQLId(mockIssue.id)}`,
    );
  });

  describe('when mouseup event is called on the card', () => {
    beforeEach(() => {
      mountComponent({ mountOptions: { attachTo: document.body } });
    });

    describe('when clicking on card', () => {
      beforeEach(async () => {
        await selectCard();
        await waitForPromises();
      });

      it('set active board item on client', () => {
        expect(mockSetActiveBoardItemResolver).toHaveBeenCalledWith(
          {},
          {
            boardItem: mockIssue,
            listId: 'gid://gitlab/List/2',
          },
          expect.anything(),
          expect.anything(),
        );

        expect(document.activeElement).toEqual(findBoardCardButton().element);
      });
    });
  });

  describe('when card is loading', () => {
    it('card is disabled and user cannot drag', () => {
      mountComponent({ item: { ...mockIssue, isLoading: true } });

      expect(wrapper.classes()).toContain('is-disabled');
      expect(wrapper.classes()).not.toContain('gl-cursor-grab');
    });
  });

  describe('when card is not loading', () => {
    it('user can drag', () => {
      mountComponent();

      expect(wrapper.classes()).not.toContain('is-disabled');
      expect(wrapper.classes()).toContain('gl-cursor-grab');
    });
  });

  describe('epic colors', () => {
    const borderClasses = ['gl-pl-4', 'gl-border-l-solid', 'gl-border-l-4'];

    it.each`
      description                                  | color             | expectedColor
      ${'uses the epic color'}                     | ${mockEpic.color} | ${mockEpic.color}
      ${'uses the default color when none is set'} | ${null}           | ${DEFAULT_EPIC_COLORS}
    `('$description', ({ color, expectedColor }) => {
      mountComponent({ item: { ...mockEpic, color }, isEpicBoard: true });

      expect(findBoardCardButton().attributes('style')).toBe(
        `border-left-color: ${expectedColor};`,
      );
      expect(findBoardCardButton().classes()).toEqual(expect.arrayContaining(borderClasses));
    });

    it('does not render border if color is not present on issue board', () => {
      mountComponent({
        item: {
          ...mockIssue,
          color: null,
        },
      });

      expect(findBoardCardButton().classes()).not.toEqual(expect.arrayContaining(borderClasses));
      expect(findBoardCardButton().attributes('style')).toBe('');
    });
  });

  describe('when item is incident', () => {
    beforeEach(async () => {
      mountComponent({
        item: {
          ...mockIssue,
          workItemType: { id: 'gid://gitlab/WorkItems::Type/2', name: 'Incident' },
        },
      });
      await resolveQuery(workItemTypesConfigurationQuery);
      await selectCard();
    });

    it('should redirect to the incident page on card click', () => {
      expect(visitUrl).toHaveBeenCalledWith(mockIssue.webPath);
    });
  });

  describe('when item is ticket', () => {
    beforeEach(async () => {
      mountComponent({
        item: {
          ...mockIssue,
          workItemType: { id: 'gid://gitlab/WorkItems::Type/9', name: 'Ticket' },
        },
      });
      await resolveQuery(workItemTypesConfigurationQuery);
      await selectCard();
    });

    it('should redirect to the legacy issue page on card click', () => {
      expect(visitUrl).toHaveBeenCalledWith(mockIssue.webPath);
    });
  });
});
