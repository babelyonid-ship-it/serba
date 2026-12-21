import initBoards from '~/boards';
import { navigationType } from '~/lib/utils/common_utils';
import { useMockLocationHelper } from 'helpers/mock_window_location_helper';
import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';

jest.mock('~/lib/utils/vue3compat/init_vue_app');

describe('initBoards', () => {
  useMockLocationHelper();

  const setNavigationType = (type) => {
    Object.defineProperty(window.performance, 'navigation', {
      value: { type },
      configurable: true,
    });
  };

  const showPage = ({ persisted = false } = {}) => {
    const event = new Event('pageshow');
    event.persisted = persisted;
    window.dispatchEvent(event);
  };

  // Each call adds another pageshow listener, so a call per test would stack the reloads.
  beforeAll(() => {
    setHTMLFixture(
      '<div id="js-issuable-board-app" data-board-id="1" data-parent="project"></div>',
    );
    initBoards();
  });

  afterAll(() => {
    resetHTMLFixture();
  });

  beforeEach(() => {
    setNavigationType(navigationType.TYPE_NAVIGATE);
  });

  it('does not reload on a normal page load', () => {
    showPage();

    expect(window.location.reload).not.toHaveBeenCalled();
  });

  describe('when the page comes back from the browser cache', () => {
    beforeEach(() => {
      showPage({ persisted: true });
    });

    it('reloads the page so the board does not show stale issues', () => {
      expect(window.location.reload).toHaveBeenCalledTimes(1);
    });
  });

  describe('when the page is reached with browser back', () => {
    beforeEach(() => {
      setNavigationType(navigationType.TYPE_BACK_FORWARD);
      showPage();
    });

    it('reloads the page', () => {
      expect(window.location.reload).toHaveBeenCalledTimes(1);
    });
  });
});
