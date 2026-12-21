// eslint-disable-next-line no-restricted-syntax -- test mocks viewport breakpoints used by the source module
import { GlBreakpointInstance, breakpoints } from '@gitlab/ui/src/utils';
import { getCookie, setCookie } from '~/lib/utils/common_utils';
import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import { sidebarState } from '~/super_sidebar/state';
import {
  SIDEBAR_COLLAPSED_CLASS,
  SIDEBAR_COLLAPSED_COOKIE,
  SIDEBAR_COLLAPSED_COOKIE_EXPIRATION,
  toggleSuperSidebarCollapsed,
  toggleSuperSidebarIconOnly,
  initSuperSidebarCollapsedState,
  findPage,
  bindSuperSidebarCollapsedEvents,
} from '~/super_sidebar/super_sidebar_collapsed_state_manager';

const { xl, sm } = breakpoints;

jest.mock('~/lib/utils/common_utils', () => ({
  getCookie: jest.fn(),
  setCookie: jest.fn(),
}));

const pageHasCollapsedClass = (hasClass) => {
  if (hasClass) {
    expect(findPage().classList).toContain(SIDEBAR_COLLAPSED_CLASS);
  } else {
    expect(findPage().classList).not.toContain(SIDEBAR_COLLAPSED_CLASS);
  }
};

describe('Super Sidebar Collapsed State Manager', () => {
  beforeEach(() => {
    setHTMLFixture(`
      <div class="page-with-super-sidebar">
        <aside class="super-sidebar"></aside>
      </div>
    `);
  });

  afterEach(() => {
    resetHTMLFixture();
  });

  describe('toggleSuperSidebarCollapsed', () => {
    it('does not save cookie', () => {
      jest.spyOn(GlBreakpointInstance, 'windowWidth').mockReturnValue(xl);

      toggleSuperSidebarCollapsed(true);

      pageHasCollapsedClass(true);
      expect(setCookie).not.toHaveBeenCalled();
    });
  });

  describe('initSuperSidebarCollapsedState', () => {
    it('does not collapse sidebar on desktop', () => {
      jest.spyOn(GlBreakpointInstance, 'windowWidth').mockReturnValue(xl);
      getCookie.mockReturnValue('true');

      initSuperSidebarCollapsedState();

      expect(findPage().classList).not.toContain(SIDEBAR_COLLAPSED_CLASS);
      expect(sidebarState.isCollapsed).toBe(false);
    });

    describe('when cookie is true', () => {
      beforeEach(() => {
        jest.spyOn(GlBreakpointInstance, 'windowWidth').mockReturnValue(xl);
        getCookie.mockReturnValue('true');
        initSuperSidebarCollapsedState();
      });

      it('sets only `isIconOnly` (not `isCollapsed`) to true', () => {
        expect(sidebarState.isIconOnly).toBe(true);
        expect(sidebarState.isCollapsed).toBe(false);
      });
    });

    describe('when cookie is false', () => {
      beforeEach(() => {
        jest.spyOn(GlBreakpointInstance, 'windowWidth').mockReturnValue(xl);
        getCookie.mockReturnValue('false');
        initSuperSidebarCollapsedState();
      });

      it('sets `isIconOnly` to false', () => {
        expect(sidebarState.isIconOnly).toBe(false);
        expect(sidebarState.isCollapsed).toBe(false);
      });
    });
  });

  describe('bindSuperSidebarCollapsedEvents', () => {
    describe('handles width change', () => {
      let removeEventListener;

      afterEach(() => {
        removeEventListener();
      });

      describe.each`
        initialWindowWidth | updatedWindowWidth | hasClassBeforeResize | hasClassAfterResize
        ${xl}              | ${sm}              | ${false}             | ${true}
        ${sm}              | ${xl}              | ${true}              | ${false}
        ${xl}              | ${xl}              | ${false}             | ${false}
        ${sm}              | ${sm}              | ${true}              | ${true}
      `(
        'when changing width from $initialWindowWidth to $updatedWindowWidth',
        ({ initialWindowWidth, updatedWindowWidth, hasClassBeforeResize, hasClassAfterResize }) => {
          beforeEach(() => {
            getCookie.mockReturnValue(undefined);
            window.innerWidth = initialWindowWidth;
            initSuperSidebarCollapsedState();
          });

          it(`has the collapsed class before resize: ${hasClassBeforeResize}, and after resize: ${hasClassAfterResize}`, () => {
            pageHasCollapsedClass(hasClassBeforeResize);

            removeEventListener = bindSuperSidebarCollapsedEvents();

            window.innerWidth = updatedWindowWidth;
            window.dispatchEvent(new Event('resize'));

            pageHasCollapsedClass(hasClassAfterResize);
          });
        },
      );
    });
  });

  describe('toggleSuperSidebarIconOnly', () => {
    beforeEach(() => {
      sidebarState.isIconOnly = false;
    });

    describe('when called without parameters', () => {
      beforeEach(() => {
        toggleSuperSidebarIconOnly();
      });

      it('toggles isIconOnly state', () => {
        expect(sidebarState.isIconOnly).toBe(true);

        toggleSuperSidebarIconOnly();
        expect(sidebarState.isIconOnly).toBe(false);
      });
    });

    describe('when a value is provided', () => {
      beforeEach(() => {
        toggleSuperSidebarIconOnly(true);
      });

      it('sets isIconOnly to specific value', () => {
        expect(sidebarState.isIconOnly).toBe(true);
      });
    });

    it('saves toggle state as cookie', () => {
      toggleSuperSidebarIconOnly(false);

      expect(setCookie).toHaveBeenCalledWith(SIDEBAR_COLLAPSED_COOKIE, false, {
        expires: SIDEBAR_COLLAPSED_COOKIE_EXPIRATION,
      });
    });
  });
});
