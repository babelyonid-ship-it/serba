import { useLocalStorageSpy } from 'helpers/local_storage_helper';
import { useMockLocationHelper } from 'helpers/mock_window_location_helper';
import { ALERT_LOCALSTORAGE_KEY } from '~/jira_connect/subscriptions/constants';
import {
  persistAlert,
  retrieveAlert,
  getJwt,
  getContextJwtLifetime,
  setContextJwt,
  reloadPage,
  sizeToParent,
} from '~/jira_connect/subscriptions/utils';

describe('JiraConnect utils', () => {
  describe('alert utils', () => {
    useLocalStorageSpy();

    it.each`
      arg                                                                                 | expectedRetrievedValue
      ${{ title: 'error' }}                                                               | ${{ title: 'error' }}
      ${{ title: 'error', randomKey: 'test' }}                                            | ${{ title: 'error' }}
      ${{ title: 'error', message: 'error message', linkUrl: 'link', variant: 'danger' }} | ${{ title: 'error', message: 'error message', linkUrl: 'link', variant: 'danger' }}
      ${undefined}                                                                        | ${{}}
    `(
      'persists and retrieves alert data from localStorage for arg $arg',
      ({ arg, expectedRetrievedValue }) => {
        persistAlert(arg);

        expect(localStorage.setItem).toHaveBeenCalledWith(
          ALERT_LOCALSTORAGE_KEY,
          JSON.stringify(expectedRetrievedValue),
        );

        const retrievedValue = retrieveAlert();

        expect(localStorage.getItem).toHaveBeenCalledWith(ALERT_LOCALSTORAGE_KEY);
        expect(retrievedValue).toEqual(expectedRetrievedValue);
      },
    );
  });

  describe('AP object utils', () => {
    afterEach(() => {
      global.AP = null;
    });

    describe('getJwt', () => {
      const mockJwt = 'jwt';
      const getTokenSpy = jest.fn((callback) => callback(mockJwt));

      describe('when AP.context.getToken is a function', () => {
        beforeEach(() => {
          global.AP = {
            context: {
              getToken: getTokenSpy,
            },
          };
        });

        it('resolves to the function call', async () => {
          const jwt = await getJwt();

          expect(getTokenSpy).toHaveBeenCalled();
          expect(jwt).toBe(mockJwt);
        });
      });

      describe('when AP.context.getToken is not a function', () => {
        it('resolves to undefined', async () => {
          const jwt = await getJwt();

          expect(getTokenSpy).not.toHaveBeenCalled();
          expect(jwt).toBeUndefined();
        });
      });

      describe('with a context token from the page', () => {
        beforeEach(() => {
          setContextJwt('page-jwt');
        });

        afterEach(() => {
          setContextJwt(undefined);
        });

        describe('when AP.context.getToken is not a function', () => {
          it('resolves to the page token', async () => {
            expect(await getJwt()).toBe('page-jwt');
          });
        });

        describe('when AP.context.getToken is a function', () => {
          beforeEach(() => {
            global.AP = { context: { getToken: getTokenSpy } };
          });

          it('resolves to the Jira token', async () => {
            expect(await getJwt()).toBe(mockJwt);
          });
        });
      });
    });

    describe('reloadPage', () => {
      const reloadSpy = jest.fn();

      useMockLocationHelper();

      describe('when AP.navigator.reload is a function', () => {
        beforeEach(() => {
          global.AP = {
            navigator: {
              reload: reloadSpy,
            },
          };
        });

        it('calls the function', async () => {
          await reloadPage();

          expect(reloadSpy).toHaveBeenCalled();
          expect(window.location.reload).not.toHaveBeenCalled();
        });
      });

      describe('when AP.navigator.reload is not a function', () => {
        it('calls window.location.reload', async () => {
          await reloadPage();

          expect(reloadSpy).not.toHaveBeenCalled();
          expect(window.location.reload).toHaveBeenCalled();
        });
      });
    });

    describe('sizeToParent', () => {
      const sizeToParentSpy = jest.fn();

      describe('when AP.sizeToParent is a function', () => {
        beforeEach(() => {
          global.AP = {
            sizeToParent: sizeToParentSpy,
          };
        });

        it('calls the function', async () => {
          await sizeToParent();

          expect(sizeToParentSpy).toHaveBeenCalled();
        });
      });

      describe('when AP.sizeToParent is not a function', () => {
        it('does nothing', async () => {
          await sizeToParent();

          expect(sizeToParentSpy).not.toHaveBeenCalled();
        });
      });
    });

    describe('getContextJwtLifetime', () => {
      const tokenWith = (payload) => `header.${btoa(JSON.stringify(payload))}.signature`;

      afterEach(() => {
        setContextJwt(undefined);
      });

      it('returns the lifetime of the context token in milliseconds', () => {
        setContextJwt(tokenWith({ iat: 1700000000, exp: 1700000900 }));

        expect(getContextJwtLifetime()).toBe(900000);
      });

      it.each`
        scenario                | jwt
        ${'without a token'}    | ${undefined}
        ${'without an expiry'}  | ${tokenWith({ iat: 1700000000 })}
        ${'without issue time'} | ${tokenWith({ exp: 1700000900 })}
        ${'with a bad token'}   | ${'not-a-jwt'}
      `('returns null $scenario', ({ jwt }) => {
        setContextJwt(jwt);

        expect(getContextJwtLifetime()).toBe(null);
      });
    });
  });
});
