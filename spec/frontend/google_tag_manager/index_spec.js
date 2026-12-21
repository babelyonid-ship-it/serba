import { trackTrialAcceptTerms } from 'ee_else_ce/google_tag_manager';

describe('~/google_tag_manager/index', () => {
  describe('No listener events', () => {
    describe('when trackTrialAcceptTerms is invoked', () => {
      it('returns undefined', () => {
        expect(trackTrialAcceptTerms()).toBeUndefined();
      });
    });
  });
});
