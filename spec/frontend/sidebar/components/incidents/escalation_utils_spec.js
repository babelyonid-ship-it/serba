import { STATUS_ACKNOWLEDGED } from '~/sidebar/constants';
import { getStatusLabel } from '~/sidebar/utils';

describe('EscalationUtils', () => {
  describe('getStatusLabel', () => {
    describe('when provided with a valid status', () => {
      let label;

      beforeEach(() => {
        label = getStatusLabel(STATUS_ACKNOWLEDGED);
      });

      it('returns a label', () => {
        expect(label).toEqual('Acknowledged');
      });
    });

    describe('when status is null', () => {
      let label;

      beforeEach(() => {
        label = getStatusLabel(null);
      });

      it("returns 'None'", () => {
        expect(label).toEqual('None');
      });
    });
  });
});
