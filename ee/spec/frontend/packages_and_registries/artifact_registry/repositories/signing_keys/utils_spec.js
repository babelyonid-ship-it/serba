import * as Sentry from '~/sentry/sentry_browser_wrapper';
import {
  reportError,
  retryAfter,
  retryErrorMessage,
  shortFingerprint,
} from 'ee/packages_and_registries/artifact_registry/repositories/signing_keys/utils';

jest.mock('~/sentry/sentry_browser_wrapper');

const graphQLError = (...extensions) => ({
  graphQLErrors: extensions.map((extension) => ({ message: 'Error', extensions: extension })),
});

describe('signing keys utils', () => {
  describe('retryAfter', () => {
    it.each`
      case                              | error                                                      | seconds
      ${'an error with retry_after'}    | ${graphQLError({ retry_after: 30 })}                       | ${30}
      ${'retry_after on a later error'} | ${graphQLError({ request_id: 'abc' }, { retry_after: 5 })} | ${5}
      ${'retry_after of zero'}          | ${graphQLError({ retry_after: 0 })}                        | ${0}
      ${'an error without retry_after'} | ${graphQLError({ request_id: 'abc' })}                     | ${null}
      ${'an error without extensions'}  | ${{ graphQLErrors: [{ message: 'Error' }] }}               | ${null}
      ${'a network error'}              | ${new Error('Network error')}                              | ${null}
      ${'no error'}                     | ${undefined}                                               | ${null}
    `('returns $seconds for $case', ({ error, seconds }) => {
      expect(retryAfter(error)).toBe(seconds);
    });
  });

  describe('reportError', () => {
    it('reports an error without retry_after', () => {
      const error = new Error('Network error');

      reportError(error);

      expect(Sentry.captureException).toHaveBeenCalledWith(error);
    });

    it('does not report an error with retry_after', () => {
      reportError(graphQLError({ retry_after: 30 }));

      expect(Sentry.captureException).not.toHaveBeenCalled();
    });
  });

  describe('retryErrorMessage', () => {
    const retryMessageFor = (seconds) =>
      seconds === 1 ? 'Try again in %{seconds} second.' : 'Try again in %{seconds} seconds.';

    it.each`
      case                              | error                                  | message
      ${'an error with retry_after'}    | ${graphQLError({ retry_after: 30 })}   | ${'Try again in 30 seconds.'}
      ${'retry_after of one second'}    | ${graphQLError({ retry_after: 1 })}    | ${'Try again in 1 second.'}
      ${'retry_after of 1,000 seconds'} | ${graphQLError({ retry_after: 1000 })} | ${'Try again in 1,000 seconds.'}
      ${'an error without retry_after'} | ${graphQLError({ request_id: 'abc' })} | ${'Generic.'}
      ${'a network error'}              | ${new Error('Network error')}          | ${'Generic.'}
    `('returns "$message" for $case', ({ error, message }) => {
      expect(retryErrorMessage(error, 'Generic.', retryMessageFor)).toBe(message);
    });
  });

  describe('shortFingerprint', () => {
    it.each`
      fingerprint                                   | short
      ${'0123456789ABCDEF0123456789ABCDEF6F093D8A'} | ${'89ABCDEF6F093D8A'}
      ${null}                                       | ${''}
    `('returns the last 16 characters of $fingerprint', ({ fingerprint, short }) => {
      expect(shortFingerprint(fingerprint)).toBe(short);
    });
  });
});
