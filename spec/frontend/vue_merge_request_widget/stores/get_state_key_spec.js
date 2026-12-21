import getStateKey from '~/vue_merge_request_widget/stores/get_state_key';

describe('getStateKey', () => {
  it('should return proper state name', () => {
    const context = {
      mergeStatus: 'checked',
      autoMergeEnabled: false,
      canMerge: true,
      onlyAllowMergeIfPipelineSucceeds: false,
      isPipelineFailed: false,
      hasMergeableDiscussionsState: false,
      isPipelineBlocked: false,
      canBeMerged: false,
      projectArchived: false,
      branchMissing: false,
      commitsCount: 2,
      hasConflicts: false,
      draft: false,
      mergeabilityChecks: [],
    };
    const bound = getStateKey.bind(context);

    expect(bound()).toEqual('readyToMerge');

    context.canMerge = true;
    context.isSHAMismatch = true;

    expect(bound()).toEqual('shaMismatch');

    context.commitsCount = 0;

    expect(bound()).toEqual('nothingToMerge');

    context.commitsCount = 1;
    context.branchMissing = true;

    expect(bound()).toEqual('missingBranch');

    context.projectArchived = true;

    expect(bound()).toEqual('archived');
  });

  const createContext = (context) => ({
    commitsCount: 2,
    canMerge: true,
    autoMergeEnabled: false,
    preferredAutoMergeStrategy: null,
    mergeabilityChecks: [],
    ...context,
  });

  describe.each`
    preparing | commitsCount | expected
    ${true}   | ${0}         | ${'preparing'}
    ${true}   | ${2}         | ${'preparing'}
    ${false}  | ${0}         | ${'nothingToMerge'}
  `(
    'when preparing is $preparing and there are $commitsCount commits',
    ({ preparing, commitsCount, expected }) => {
      let context;

      beforeEach(() => {
        context = createContext({ preparing, commitsCount });
      });

      it(`returns ${expected}`, () => {
        expect(getStateKey.call(context)).toBe(expected);
      });
    },
  );

  describe('mergeability checks', () => {
    describe.each`
      description             | mergeabilityChecks                                      | expected
      ${'are not loaded'}     | ${null}                                                 | ${null}
      ${'are still checking'} | ${[{ identifier: 'CI_MUST_PASS', status: 'CHECKING' }]} | ${null}
      ${'have a failure'}     | ${[{ identifier: 'DRAFT_STATUS', status: 'FAILED' }]}   | ${'mergeChecksFailed'}
    `('when the checks $description', ({ mergeabilityChecks, expected }) => {
      let context;

      beforeEach(() => {
        context = createContext({ mergeabilityChecks });
      });

      it(`returns ${expected}`, () => {
        expect(getStateKey.call(context)).toBe(expected);
      });
    });

    describe('when a check fails but an auto-merge strategy is available', () => {
      let context;

      beforeEach(() => {
        context = createContext({
          preferredAutoMergeStrategy: 'merge_when_checks_pass',
          mergeabilityChecks: [{ identifier: 'CI_MUST_PASS', status: 'FAILED' }],
        });
      });

      it('returns readyToMerge', () => {
        expect(getStateKey.call(context)).toBe('readyToMerge');
      });
    });

    describe('when a check fails and auto-merge is already enabled', () => {
      let context;

      beforeEach(() => {
        context = createContext({
          autoMergeEnabled: true,
          preferredAutoMergeStrategy: 'merge_when_checks_pass',
          mergeabilityChecks: [{ identifier: 'CI_MUST_PASS', status: 'FAILED' }],
        });
      });

      it('returns mergeChecksFailed', () => {
        expect(getStateKey.call(context)).toBe('mergeChecksFailed');
      });
    });
  });
});
