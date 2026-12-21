import { getCiStatusIcon } from '~/ci/common/status_icons';

describe('getCiStatusIcon', () => {
  it.each`
    status                    | expectedIcon
    ${'success'}              | ${'status_success'}
    ${'waiting_for_resource'} | ${'status-waiting'}
    ${'waiting_for_callback'} | ${'status_pending'}
    ${'canceling'}            | ${'status_canceled'}
  `('returns "$expectedIcon" for "$status"', ({ status, expectedIcon }) => {
    expect(getCiStatusIcon(status)).toBe(expectedIcon);
  });

  it('returns undefined for an unknown status', () => {
    expect(getCiStatusIcon('unknown_status')).toBeUndefined();
  });

  it.each(['constructor', 'toString', 'hasOwnProperty', '__proto__'])(
    'returns undefined for the Object.prototype name "%s"',
    (status) => {
      expect(getCiStatusIcon(status)).toBeUndefined();
    },
  );
});
