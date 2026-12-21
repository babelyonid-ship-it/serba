import {
  isRetryableQueryError,
  scheduleQueryRetry,
} from 'ee/security_orchestration/graphql/query_retry';

const networkError = (statusCode) => ({ networkError: { statusCode } });

describe('query retry', () => {
  describe('isRetryableQueryError', () => {
    it.each`
      description                                    | error                                             | retryable
      ${'a request with no response'}                | ${{ networkError: new Error('Failed to fetch') }} | ${true}
      ${'a 500 response'}                            | ${networkError(500)}                              | ${true}
      ${'a 503 response'}                            | ${networkError(503)}                              | ${true}
      ${'a 404 response'}                            | ${networkError(404)}                              | ${false}
      ${'a GraphQL error'}                           | ${{ graphQLErrors: [{ message: 'Failed' }] }}     | ${false}
      ${'a GraphQL error with a null network error'} | ${{ networkError: null, graphQLErrors: [{}] }}    | ${false}
      ${'no error'}                                  | ${undefined}                                      | ${false}
    `('returns $retryable for $description', ({ error, retryable }) => {
      expect(isRetryableQueryError(error)).toBe(retryable);
    });
  });

  describe('scheduleQueryRetry', () => {
    let refetch;

    beforeEach(() => {
      refetch = jest.fn();
    });

    it.each`
      retryCount | delay
      ${0}       | ${1000}
      ${1}       | ${3000}
    `('refetches $delay ms after retry number $retryCount', ({ retryCount, delay }) => {
      expect(scheduleQueryRetry({ error: networkError(500), retryCount, refetch })).not.toBe(null);

      jest.advanceTimersByTime(delay - 1);
      expect(refetch).not.toHaveBeenCalled();

      jest.advanceTimersByTime(1);
      expect(refetch).toHaveBeenCalledTimes(1);
    });

    it('schedules nothing once the retries run out', () => {
      expect(scheduleQueryRetry({ error: networkError(500), retryCount: 2, refetch })).toBe(null);

      jest.runAllTimers();
      expect(refetch).not.toHaveBeenCalled();
    });

    it('schedules nothing for an error a retry cannot fix', () => {
      expect(scheduleQueryRetry({ error: { graphQLErrors: [{}] }, retryCount: 0, refetch })).toBe(
        null,
      );

      jest.runAllTimers();
      expect(refetch).not.toHaveBeenCalled();
    });
  });
});
