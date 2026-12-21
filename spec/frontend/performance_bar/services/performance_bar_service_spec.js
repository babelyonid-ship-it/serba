import PerformanceBarService from '~/performance_bar/services/performance_bar_service';

describe('PerformanceBarService', () => {
  describe('callbackParams', () => {
    describe('fireCallback', () => {
      function fireCallback(response, peekUrl) {
        return PerformanceBarService.callbackParams(response, peekUrl)[0];
      }

      describe('when the request URL is the peek URL', () => {
        let response;
        let peekUrl;

        beforeEach(() => {
          response = { headers: { 'x-request-id': '123' }, config: { url: '/peek' } };
          peekUrl = '/peek';
        });

        it('returns false', () => {
          expect(fireCallback(response, peekUrl)).toBe(false);
        });
      });

      describe('when there is no request ID', () => {
        let response;
        let peekUrl;

        beforeEach(() => {
          response = { headers: {}, config: { url: '/request' } };
          peekUrl = '/peek';
        });

        it('returns false', () => {
          expect(fireCallback(response, peekUrl)).toBe(false);
        });
      });

      describe('when the response is from the cache', () => {
        let response;
        let peekUrl;

        beforeEach(() => {
          response = {
            headers: { 'x-request-id': '123', 'x-gitlab-from-cache': 'true' },
            url: '/request',
          };
          peekUrl = '/peek';
        });

        it('returns false', () => {
          expect(fireCallback(response, peekUrl)).toBe(false);
        });
      });

      describe('when the request is an API request', () => {
        let response;
        let peekUrl;

        beforeEach(() => {
          response = { headers: { 'x-request-id': '123' }, config: { url: '/api/' } };
          peekUrl = '/peek';
        });

        it('returns true', () => {
          expect(fireCallback(response, peekUrl)).toBe(true);
        });
      });

      it('returns true for all other requests', () => {
        expect(
          fireCallback(
            { headers: { 'x-request-id': '123' }, config: { url: '/request' } },
            '/peek',
          ),
        ).toBe(true);
      });
    });

    describe('requestId', () => {
      function requestId(response, peekUrl) {
        return PerformanceBarService.callbackParams(response, peekUrl)[1];
      }

      it('gets the request ID from the headers', () => {
        expect(requestId({ headers: { 'x-request-id': '123' } }, '/peek')).toBe('123');
      });
    });

    describe('requestUrl', () => {
      function requestUrl(response, peekUrl) {
        return PerformanceBarService.callbackParams(response, peekUrl)[2];
      }

      it('gets the request URL from response.config', () => {
        expect(requestUrl({ headers: {}, config: { url: '/config-url' } }, '/peek')).toBe(
          '/config-url',
        );
      });
    });

    describe('operationName', () => {
      function requestUrl(response, peekUrl) {
        return PerformanceBarService.callbackParams(response, peekUrl)[4];
      }

      it('gets the operation name from response.config', () => {
        expect(
          requestUrl({ headers: {}, config: { operationName: 'someOperation' } }, '/peek'),
        ).toBe('someOperation');
      });
    });
  });
});
