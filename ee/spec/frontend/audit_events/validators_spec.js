import { sample } from 'lodash-es';
import { AVAILABLE_TOKEN_TYPES } from 'ee/audit_events/constants';
import { filterTokenOptionsValidator } from 'ee/audit_events/validators';

describe('filterTokenOptionsValidator', () => {
  describe('when the input contains a valid token type', () => {
    let input;

    beforeEach(() => {
      input = [{ type: sample(AVAILABLE_TOKEN_TYPES) }];
    });

    it('returns true', () => {
      expect(filterTokenOptionsValidator(input)).toEqual(true);
    });
  });

  describe('when the input contains an invalid token type', () => {
    let input;

    beforeEach(() => {
      input = [{ type: 'InvalidType' }];
    });

    it('returns false', () => {
      expect(filterTokenOptionsValidator(input)).toEqual(false);
    });
  });
});
