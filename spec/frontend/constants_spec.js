import * as constants from '~/constants';

describe('Global JS constants', () => {
  describe('getModifierKey()', () => {
    afterEach(() => {
      delete window.gl;
    });

    describe.each`
      isMac    | removeSuffix | expectedKey
      ${true}  | ${false}     | ${'⌘'}
      ${false} | ${false}     | ${'Ctrl+'}
      ${true}  | ${true}      | ${'⌘'}
      ${false} | ${true}      | ${'Ctrl'}
    `(
      'when isMac=$isMac and removeSuffix=$removeSuffix',
      ({ isMac, removeSuffix, expectedKey }) => {
        beforeEach(() => {
          Object.assign(window, {
            gl: {
              client: {
                isMac,
              },
            },
          });
        });

        it('returns correct keystroke', () => {
          expect(constants.getModifierKey(removeSuffix)).toBe(expectedKey);
        });
      },
    );
  });
});
