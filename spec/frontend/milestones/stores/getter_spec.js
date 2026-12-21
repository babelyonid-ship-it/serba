import * as getters from '~/milestones/stores/getters';

describe('Milestone comboxbox Vuex store getters', () => {
  describe('isLoading', () => {
    describe.each`
      requestCount | isLoading
      ${2}         | ${true}
      ${1}         | ${true}
      ${0}         | ${false}
      ${-1}        | ${false}
    `('when requestCount is $requestCount', ({ requestCount, isLoading }) => {
      it(`returns ${isLoading}`, () => {
        expect(getters.isLoading({ requestCount })).toBe(isLoading);
      });
    });
  });

  describe('groupMilestonesEnabled', () => {
    describe.each([
      ['1', true, true],
      ['1', false, false],
      ['', true, false],
      ['', false, false],
      [null, true, false],
    ])(
      'when groupId is %p and groupMilestonesAvailable is %p',
      (groupId, groupMilestonesAvailable, groupMilestonesEnabled) => {
        it(`returns ${groupMilestonesEnabled}`, () => {
          expect(getters.groupMilestonesEnabled({ groupId, groupMilestonesAvailable })).toBe(
            groupMilestonesEnabled,
          );
        });
      },
    );
  });
});
