import * as httpStatus from '~/lib/utils/http_status';

describe('HTTP status', () => {
  describe('successCodes', () => {
    it('lists the 2xx statuses', () => {
      expect(httpStatus.successCodes).toEqual([200, 201, 202, 203, 204, 205, 206, 207, 208, 226]);
    });
  });
});
