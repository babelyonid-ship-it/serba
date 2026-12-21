import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import Sidebar from '~/right_sidebar';

jest.mock('~/tooltips');

describe('Sidebar', () => {
  let sidebar;

  const findAside = () => document.querySelector('aside.right-sidebar');
  const clickToggle = () => document.querySelector('.js-sidebar-toggle').click();

  beforeEach(() => {
    setHTMLFixture(`
      <div class="layout-page">
        <aside class="right-sidebar right-sidebar-expanded" style="transition-duration: 0.2s">
          <span class="js-sidebar-toggle-container" data-is-expanded="true"></span>
          <a href="#" class="js-sidebar-toggle"></a>
        </aside>
      </div>
    `);

    sidebar = new Sidebar();
  });

  afterEach(() => {
    sidebar.removeListeners();
    resetHTMLFixture();
  });

  describe('when the toggle is clicked', () => {
    it('collapses the sidebar', () => {
      clickToggle();

      expect(findAside().classList).toContain('right-sidebar-collapsed');
    });

    it('ignores a second click until the transition time has passed', () => {
      clickToggle();
      jest.advanceTimersByTime(199);
      clickToggle();

      expect(findAside().classList).toContain('right-sidebar-collapsed');
    });

    it('expands the sidebar again after the transition time, without a `transitionend` event', () => {
      clickToggle();
      jest.advanceTimersByTime(200);
      clickToggle();

      expect(findAside().classList).toContain('right-sidebar-expanded');
    });
  });
});
