import { readCreationRequests } from '~/vue_merge_request_widget/components/pipeline/utils';

const pipelineGid = (id) => `gid://gitlab/Ci::Pipeline/${id}`;
const inProgress = (id) => ({ id, status: 'IN_PROGRESS', pipelineId: null });
const succeeded = (id, pipelineId) => ({
  id,
  status: 'SUCCEEDED',
  pipelineId: pipelineGid(pipelineId),
});
const failed = (id) => ({ id, status: 'FAILED', pipelineId: null });

describe('readCreationRequests', () => {
  const read = (creationRequests, { started = [], shownPipelineId = 5 } = {}) =>
    readCreationRequests({
      creationRequests,
      seenCreationRequestIds: new Set(started),
      shownPipelineId,
    });

  it.each`
    case                                                 | creationRequests                           | started       | expected
    ${'no requests'}                                     | ${[]}                                      | ${[]}         | ${{ isCreating: false, newPipelineId: null }}
    ${'a request in progress'}                           | ${[inProgress('1')]}                       | ${[]}         | ${{ isCreating: true, newPipelineId: null }}
    ${'a request the row never saw start'}               | ${[succeeded('1', 8)]}                     | ${[]}         | ${{ isCreating: false, newPipelineId: null }}
    ${'a started request that failed'}                   | ${[failed('1')]}                           | ${['1']}      | ${{ isCreating: false, newPipelineId: null }}
    ${'a started request with a newer pipeline'}         | ${[succeeded('1', 8)]}                     | ${['1']}      | ${{ isCreating: false, newPipelineId: 8 }}
    ${'a started request with the shown pipeline'}       | ${[succeeded('1', 5)]}                     | ${['1']}      | ${{ isCreating: false, newPipelineId: null }}
    ${'a started request with an older pipeline'}        | ${[succeeded('1', 4)]}                     | ${['1']}      | ${{ isCreating: false, newPipelineId: null }}
    ${'seen requests, by numeric pipeline id'}           | ${[succeeded('1', 9), succeeded('2', 10)]} | ${['1', '2']} | ${{ isCreating: false, newPipelineId: 10 }}
    ${'a newer pipeline of a request the row never saw'} | ${[succeeded('1', 8), succeeded('2', 9)]}  | ${['1']}      | ${{ isCreating: false, newPipelineId: 8 }}
    ${'a second request in progress after a pipeline'}   | ${[succeeded('1', 8), inProgress('2')]}    | ${['1']}      | ${{ isCreating: true, newPipelineId: 8 }}
  `('reads $case', ({ creationRequests, started, expected }) => {
    expect(read(creationRequests, { started })).toMatchObject(expected);
  });

  it('adds the creation requests in progress to the seen ones', () => {
    const started = new Set(['1']);
    const result = readCreationRequests({
      creationRequests: [inProgress('2')],
      seenCreationRequestIds: started,
      shownPipelineId: 5,
    });

    expect([...result.seenCreationRequestIds]).toEqual(['1', '2']);
    expect([...started]).toEqual(['1']);
  });
});
