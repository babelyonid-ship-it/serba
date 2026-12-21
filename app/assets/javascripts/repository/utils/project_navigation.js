import { __ } from '~/locale';
import { staticBreadcrumbs } from '~/lib/utils/breadcrumbs_state';
import { setActiveNavItem } from '~/super_sidebar/utils';

export const OVERVIEW = 'overview';
export const REPOSITORY = 'repository';

const NAV_ITEM_IDS = {
  [OVERVIEW]: 'project_overview',
  [REPOSITORY]: 'files',
};

const navigationScope = (route) => route?.meta?.navigationScope ?? null;

const appCrumbs = (scope, to, router) =>
  scope === REPOSITORY
    ? [{ text: __('Repository'), href: router.resolve(to.fullPath.split('#', 1)[0]).href }]
    : [];

/**
 * Reads `meta.navigationScope` to keep the sidebar and breadcrumbs in sync.
 * Captures the server's base trail on the first client-side navigation once available,
 * then rebuilds `staticBreadcrumbs.items` from that trail and the app's crumbs.
 *
 * @param {Object} router The repository router, to resolve the breadcrumb link
 * @returns {Function} An `afterEach` navigation hook
 */
export const createProjectNavigationHook = (router) => {
  let currentScope;
  let serverScope;
  let baseItems;

  return (to, from, failure) => {
    // VueRouterCompat sets the initial route synchronously, so a duplicate navigation
    // can report the server-rendered route as `from`.
    currentScope ||= navigationScope(from);
    serverScope ||= currentScope;
    if (failure) return;

    const scope = navigationScope(to);
    if (!scope) return;

    serverScope ||= scope;
    if (currentScope) {
      const { items } = staticBreadcrumbs;
      const scopeChanged = scope !== currentScope;

      // Breadcrumbs may initialize after the router; only tree/blob server trails end in our crumb.
      if (!baseItems && items.length) {
        baseItems = serverScope === REPOSITORY ? items.slice(0, -1) : items.slice();
      }
      if (baseItems) {
        staticBreadcrumbs.items = [...baseItems, ...appCrumbs(scope, to, router)];
      }

      if (scopeChanged) setActiveNavItem(NAV_ITEM_IDS[scope]);
    }

    currentScope = scope;
  };
};
