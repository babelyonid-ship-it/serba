import { ApolloLink, Observable, execute, gql } from '@apollo/client/core';
import { HTTP_STATUS_NOT_FOUND, HTTP_STATUS_TOO_MANY_REQUESTS } from '@gitlab/frontend-utils';
import { createAlert } from '~/alert';
import { isLoggedIn } from '~/lib/utils/common_utils';
import {
  getRateLimitLink,
  SKIP_RATE_LIMIT_ALERT,
  resetRateLimitState,
} from '~/lib/apollo/rate_limit_alert_link';

jest.mock('~/alert');
jest.mock('~/lib/utils/common_utils', () => ({
  ...jest.requireActual('~/lib/utils/common_utils'),
  isLoggedIn: jest.fn(),
}));

const TEST_QUERY = gql`
  query {
    foo
  }
`;
const TEST_MUTATION = gql`
  mutation {
    foo
  }
`;
const RATE_LIMIT_CONTAINER = '.js-rate-limit-alert-container';
const THROTTLE_MS = 30000;

describe('getRateLimitLink', () => {
  let subscription;
  let observer;

  const makeSuccessLink = () => new ApolloLink(() => Observable.of({ data: { foo: 'bar' } }));

  const makeErrorLink = (statusCode) =>
    new ApolloLink(
      () =>
        new Observable((linkObserver) => {
          const error = new Error(`Request failed with ${statusCode}`);
          error.statusCode = statusCode;
          linkObserver.error(error);
        }),
    );

  // Runs one operation through the link and resolves with the subscriber's mock callbacks
  // once the operation completes or errors.
  const run = (terminatingLink, context = {}, query = TEST_QUERY) =>
    new Promise((resolve) => {
      const callbacks = { next: jest.fn(), error: jest.fn(), complete: jest.fn() };
      const link = getRateLimitLink().concat(terminatingLink);

      subscription = execute(link, { query, context }).subscribe({
        next: callbacks.next,
        error: (error) => {
          callbacks.error(error);
          resolve(callbacks);
        },
        complete: () => {
          callbacks.complete();
          resolve(callbacks);
        },
      });
    });

  afterEach(() => {
    subscription?.unsubscribe();
    resetRateLimitState();
  });

  it('returns an ApolloLink', () => {
    expect(getRateLimitLink()).toEqual(expect.any(ApolloLink));
  });

  describe('when the request succeeds', () => {
    beforeEach(async () => {
      observer = await run(makeSuccessLink());
    });

    it('forwards the response', () => {
      expect(observer.next).toHaveBeenCalledWith({ data: { foo: 'bar' } });
      expect(observer.error).not.toHaveBeenCalled();
    });

    it('does not show an alert', () => {
      expect(createAlert).not.toHaveBeenCalled();
    });
  });

  describe('when the request fails with 404', () => {
    beforeEach(async () => {
      observer = await run(makeErrorLink(HTTP_STATUS_NOT_FOUND));
    });

    it('passes the error on to the subscriber', () => {
      expect(observer.error).toHaveBeenCalledWith(
        expect.objectContaining({ statusCode: HTTP_STATUS_NOT_FOUND }),
      );
      expect(observer.next).not.toHaveBeenCalled();
    });

    it('does not show an alert', () => {
      expect(createAlert).not.toHaveBeenCalled();
    });
  });

  describe('when the request fails with 429', () => {
    describe('and the user is signed in', () => {
      beforeEach(async () => {
        isLoggedIn.mockReturnValue(true);
        observer = await run(makeErrorLink(HTTP_STATUS_TOO_MANY_REQUESTS));
      });

      it('shows the rate limit alert in the rate limit container', () => {
        expect(createAlert).toHaveBeenCalledTimes(1);
        expect(createAlert).toHaveBeenCalledWith(
          expect.objectContaining({
            message: expect.stringContaining('Rate limit reached'),
            messageLinks: { link: expect.stringContaining('rate_limits') },
            containerSelector: RATE_LIMIT_CONTAINER,
          }),
        );
      });

      it('resolves the operation with empty data', () => {
        expect(observer.next).toHaveBeenCalledTimes(1);
        expect(observer.next).toHaveBeenCalledWith({ data: {} });
        expect(observer.complete).toHaveBeenCalled();
      });

      it('does not pass the error on to the subscriber', () => {
        expect(observer.error).not.toHaveBeenCalled();
      });
    });

    describe('and the user is signed out', () => {
      beforeEach(async () => {
        isLoggedIn.mockReturnValue(false);
        observer = await run(makeErrorLink(HTTP_STATUS_TOO_MANY_REQUESTS));
      });

      it('shows the rate limit alert with a sign-in link in the rate limit container', () => {
        expect(createAlert).toHaveBeenCalledTimes(1);
        expect(createAlert).toHaveBeenCalledWith(
          expect.objectContaining({
            message: expect.stringContaining('Sign in'),
            messageLinks: {
              signInLink: expect.stringContaining('sign_in'),
              learnMoreLink: expect.stringContaining('rate_limits'),
            },
            containerSelector: RATE_LIMIT_CONTAINER,
          }),
        );
      });

      it('resolves the operation with empty data', () => {
        expect(observer.next).toHaveBeenCalledWith({ data: {} });
        expect(observer.error).not.toHaveBeenCalled();
      });
    });

    describe('and the operation sets SKIP_RATE_LIMIT_ALERT', () => {
      beforeEach(async () => {
        isLoggedIn.mockReturnValue(true);
        observer = await run(makeErrorLink(HTTP_STATUS_TOO_MANY_REQUESTS), {
          [SKIP_RATE_LIMIT_ALERT]: true,
        });
      });

      it('does not show an alert', () => {
        expect(createAlert).not.toHaveBeenCalled();
      });

      it('passes the error on to the subscriber', () => {
        expect(observer.error).toHaveBeenCalledWith(
          expect.objectContaining({ statusCode: HTTP_STATUS_TOO_MANY_REQUESTS }),
        );
        expect(observer.next).not.toHaveBeenCalled();
      });
    });

    describe('and the operation is a mutation', () => {
      beforeEach(async () => {
        isLoggedIn.mockReturnValue(true);
        observer = await run(makeErrorLink(HTTP_STATUS_TOO_MANY_REQUESTS), {}, TEST_MUTATION);
      });

      it('shows the rate limit alert', () => {
        expect(createAlert).toHaveBeenCalledTimes(1);
      });

      it('fails the operation with the rate limit message', () => {
        expect(observer.error).toHaveBeenCalledWith(
          new Error('Rate limit reached. Try again later.'),
        );
        expect(observer.next).not.toHaveBeenCalled();
      });
    });

    describe('and an alert was shown less than 30 seconds ago', () => {
      beforeEach(async () => {
        isLoggedIn.mockReturnValue(true);
        let fakeNow = 100000;
        jest.spyOn(Date, 'now').mockImplementation(() => fakeNow);

        await run(makeErrorLink(HTTP_STATUS_TOO_MANY_REQUESTS));
        fakeNow += 1000;
        observer = await run(makeErrorLink(HTTP_STATUS_TOO_MANY_REQUESTS));
      });

      it('does not show another alert', () => {
        expect(createAlert).toHaveBeenCalledTimes(1);
      });

      it('still resolves the operation with empty data', () => {
        expect(observer.next).toHaveBeenCalledWith({ data: {} });
        expect(observer.error).not.toHaveBeenCalled();
      });

      describe('and the operation is a mutation', () => {
        beforeEach(async () => {
          observer = await run(makeErrorLink(HTTP_STATUS_TOO_MANY_REQUESTS), {}, TEST_MUTATION);
        });

        it('still fails the operation with the rate limit message', () => {
          expect(createAlert).toHaveBeenCalledTimes(1);
          expect(observer.error).toHaveBeenCalledWith(
            new Error('Rate limit reached. Try again later.'),
          );
        });
      });
    });

    describe('and the last alert was shown 30 seconds ago or more', () => {
      beforeEach(async () => {
        isLoggedIn.mockReturnValue(true);
        let fakeNow = 100000;
        jest.spyOn(Date, 'now').mockImplementation(() => fakeNow);

        await run(makeErrorLink(HTTP_STATUS_TOO_MANY_REQUESTS));
        fakeNow += THROTTLE_MS;
        observer = await run(makeErrorLink(HTTP_STATUS_TOO_MANY_REQUESTS));
      });

      it('shows the alert again', () => {
        expect(createAlert).toHaveBeenCalledTimes(2);
      });

      it('resolves the operation with empty data', () => {
        expect(observer.next).toHaveBeenCalledWith({ data: {} });
        expect(observer.error).not.toHaveBeenCalled();
      });
    });
  });
});
