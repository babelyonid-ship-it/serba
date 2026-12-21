import {
  transformBoardConfig,
  formatIssueInput,
  formatListIssuesForLanes,
} from 'ee/boards/boards_util';
import { IterationIDs } from 'ee/boards/constants';
import { ListType } from '~/boards/constants';
import setWindowLocation from 'helpers/set_window_location_helper';

const listId = 'gid://gitlab/Boards::EpicList/3';

describe('formatIssueInput', () => {
  const issueInput = {
    labelIds: ['gid://gitlab/GroupLabel/5'],
    projectPath: 'gitlab-org/gitlab-test',
    id: 'gid://gitlab/Issue/11',
  };

  const expected = {
    projectPath: 'gitlab-org/gitlab-test',
    id: 'gid://gitlab/Issue/11',
    labelIds: ['gid://gitlab/GroupLabel/5'],
    assigneeIds: [],
    milestoneId: undefined,
  };

  describe('when current iteration is selected', () => {
    let result;

    beforeEach(() => {
      const boardConfig = {
        iterationId: IterationIDs.CURRENT,
      };

      result = formatIssueInput(issueInput, boardConfig);
    });

    it('adds iterationWildcardId', () => {
      expect(result).toEqual({
        ...expected,
        iterationWildcardId: 'CURRENT',
        iterationCadenceId: null,
      });
    });
  });

  it('includes iterationCadenceId and iterationId', () => {
    const boardConfig = {
      iterationId: 66,
      iterationCadenceId: 11,
    };

    const result = formatIssueInput(issueInput, boardConfig);

    expect(result).toEqual({
      ...expected,
      iterationCadenceId: 'gid://gitlab/Iterations::Cadence/11',
      iterationId: 'gid://gitlab/Iteration/66',
    });
  });
});

describe('transformBoardConfig', () => {
  const boardConfig = {
    milestoneTitle: 'milestone',
    assigneeUsername: 'username',
    labels: [
      { id: 5, title: 'Deliverable', color: '#34ebec', type: 'GroupLabel', textColor: '#333333' },
      { id: 6, title: 'On hold', color: '#34ebec', type: 'GroupLabel', textColor: '#333333' },
    ],
    weight: 0,
    iterationId: 'gid://gitlab/Iteration/1',
    iterationCadenceId: 'gid://gitlab/Iteration::Cadence/1',
  };

  it('formats url parameters from boardConfig object', () => {
    const result = transformBoardConfig(boardConfig);

    expect(result).toBe(
      'milestone_title=milestone&iteration_id=1&weight=0&assignee_username=username&label_name[]=Deliverable&label_name[]=On%20hold',
    );
  });

  it('formats url parameters from boardConfig object preventing duplicates with passed filter query', () => {
    setWindowLocation('?label_name[]=Deliverable&label_name[]=On%20hold');
    const result = transformBoardConfig(boardConfig);

    expect(result).toBe(
      'milestone_title=milestone&iteration_id=1&weight=0&assignee_username=username',
    );
  });

  describe('when iteration param is any', () => {
    let result;

    beforeEach(() => {
      const boardConfigWithCadence = {
        iterationId: IterationIDs.ANY,
        iterationCadenceId: 'gid://gitlab/Iteration::Cadence/1',
      };
      result = transformBoardConfig(boardConfigWithCadence);
    });

    it('adds iteration_cadence_id', () => {
      expect(result).toBe('iteration_id=Any&iteration_cadence_id=1');
    });
  });

  describe('when iteration param is current', () => {
    let result;

    beforeEach(() => {
      const boardConfigWithCadence = {
        iterationId: IterationIDs.CURRENT,
        iterationCadenceId: 'gid://gitlab/Iteration::Cadence/1',
      };
      result = transformBoardConfig(boardConfigWithCadence);
    });

    it('adds iteration_cadence_id', () => {
      expect(result).toBe('iteration_id=Current&iteration_cadence_id=1');
    });
  });
});

describe('formatListIssuesForLanes', () => {
  it('keeps the server order of each list, including issues without a position', () => {
    const issues = [
      { id: 'gid://gitlab/Issue/1', relativePosition: 20 },
      { id: 'gid://gitlab/Issue/2', relativePosition: null },
      { id: 'gid://gitlab/Issue/3', relativePosition: 10 },
    ];

    expect(
      formatListIssuesForLanes([
        { id: listId, listType: ListType.label, issues: { nodes: issues } },
      ]),
    ).toEqual({ [listId]: issues });
  });
});
