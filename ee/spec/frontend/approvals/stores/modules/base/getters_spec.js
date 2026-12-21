import * as getters from 'ee/approvals/stores/modules/base/getters';

describe('EE store modules base getters', () => {
  describe('isEmpty', () => {
    describe('when rules is falsey', () => {
      it('is true', () => {
        expect(getters.isEmpty({})).toBe(true);
      });
    });

    describe('when rules is empty', () => {
      it('is true', () => {
        expect(getters.isEmpty({ rules: [] })).toBe(true);
      });
    });

    describe('when rules has items', () => {
      it('is false', () => {
        expect(getters.isEmpty({ rules: [1] })).toBe(false);
      });
    });
  });
});
