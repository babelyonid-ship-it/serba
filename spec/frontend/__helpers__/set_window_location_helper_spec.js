import setWindowLocation from './set_window_location_helper';
import { TEST_HOST } from './test_constants';

// @gitlab/frontend-tests tests setWindowLocation itself. The reset lives in
// the monolith's global beforeEach, so it stays tested here.
// This relies on Jest running tests in source order, which it does by design.
// See https://github.com/facebook/jest/issues/4386 for more details.
describe('window.location resetting by global beforeEach', () => {
  const overridden = 'https://gdk.test:1234/';
  const initial = `${TEST_HOST}/`;

  it('works before an override', () => {
    expect(window.location.href).toBe(initial);
  });

  describe('overriding', () => {
    beforeEach(() => {
      setWindowLocation(overridden);
    });

    it('sets window.location.href to the override', () => {
      expect(window.location.href).toBe(overridden);
    });
  });

  it('works after an override', () => {
    expect(window.location.href).toBe(initial);
  });
});
