import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import initEpicBoardsApp from 'ee/epic_boards';
import { mountBoardApp } from './test_setup';

/**
 * Boots the group epic boards page bundle.
 *
 * @param {Object} options
 * @param {string} options.fullPath - the board's group.
 * @param {string} options.boardId - the board's global id.
 * @param {Object} [options.dataset] - overrides merged onto the epic board's dataset.
 */
export const mountEpicBoardApp = ({ fullPath, boardId, dataset = {} }) =>
  mountBoardApp({
    boardType: 'group',
    fullPath,
    boardsPath: 'epic_boards',
    bootstrap: initEpicBoardsApp,
    dataset: {
      boardId: getIdFromGraphQLId(boardId).toString(),
      epicFeatureAvailable: 'true',
      canCreateEpic: 'true',
      ...dataset,
    },
  });
