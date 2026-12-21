import { extractNavScopeFromRoute, activeNavigationWatcher } from '~/vue_shared/spa/utils';
import { updateActiveNavigation } from '~/vue_shared/spa/utils/dom_utils';

jest.mock('~/vue_shared/spa/utils/dom_utils');

describe('SPA utils index', () => {
  describe('extractNavScopeFromRoute', () => {
    it('returns empty string for an undefined route', () => {
      expect(extractNavScopeFromRoute()).toBe('');
    });

    describe('when route has no matched property', () => {
      let route;

      beforeEach(() => {
        route = {};
      });

      it('returns empty string', () => {
        expect(extractNavScopeFromRoute(route)).toBe('');
      });
    });

    describe('when matched array is empty', () => {
      let route;

      beforeEach(() => {
        route = { matched: [] };
      });

      it('returns empty string', () => {
        expect(extractNavScopeFromRoute(route)).toBe('');
      });
    });

    describe('when path has only one segment', () => {
      let route;

      beforeEach(() => {
        route = { matched: [{ path: '/dashboard' }] };
      });

      it('returns the first segment', () => {
        expect(extractNavScopeFromRoute(route)).toBe('dashboard');
      });
    });

    describe('when path has multiple segments', () => {
      let route;

      beforeEach(() => {
        route = { matched: [{ path: '/groups/my-group' }] };
      });

      it('returns the second segment', () => {
        expect(extractNavScopeFromRoute(route)).toBe('groups');
      });
    });

    describe('when the top level route has navScope meta', () => {
      let route;

      beforeEach(() => {
        route = {
          matched: [{ path: '/agents', meta: { navScope: '/my-project/-/automate' } }],
        };
      });

      it('returns the navScope meta of the top level route', () => {
        expect(extractNavScopeFromRoute(route)).toBe('/my-project/-/automate');
      });
    });
  });

  describe('activeNavigationWatcher', () => {
    const mockNext = jest.fn();

    it('calls next function', () => {
      const to = { matched: [{ path: '/projects/test' }] };
      const from = { matched: [{ path: '/groups/test' }] };

      activeNavigationWatcher(to, from, mockNext);

      expect(mockNext).toHaveBeenCalledTimes(1);
    });

    describe('when scope changes', () => {
      beforeEach(() => {
        const to = { matched: [{ path: '/projects/test' }] };
        const from = { matched: [{ path: '/groups/test' }] };

        activeNavigationWatcher(to, from, mockNext);
      });

      it('calls updateActiveNavigation', () => {
        expect(updateActiveNavigation).toHaveBeenCalledWith('projects');
      });
    });

    describe('when scope remains the same', () => {
      beforeEach(() => {
        const to = { matched: [{ path: '/projects/test1' }] };
        const from = { matched: [{ path: '/projects/test2' }] };

        activeNavigationWatcher(to, from, mockNext);
      });

      it('does not call updateActiveNavigation', () => {
        expect(updateActiveNavigation).not.toHaveBeenCalled();
      });
    });

    describe('when from route has no matched routes', () => {
      beforeEach(() => {
        const to = { matched: [{ path: '/projects/test' }] };
        const from = { matched: [] };

        activeNavigationWatcher(to, from, mockNext);
      });

      it('calls updateActiveNavigation', () => {
        expect(updateActiveNavigation).toHaveBeenCalledWith('projects');
      });
    });
  });
});
