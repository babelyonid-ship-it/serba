import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { debounce } from 'lodash-es';
import createDefaultClient from '~/lib/graphql';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import { USER_POPOVER_DELAY } from '~/vue_shared/components/user_popover/constants';
import GroupPopover from './components/group_popover.vue';

Vue.use(VueApollo);

// Group mentions render as `a.js-user-link[data-group]`. Legacy `@all` links, rendered
// before `@all` became plain text, also carry `data-group`. They have `data-author`,
// so skip them.
const groupPopoverSelector = 'a.js-user-link[data-group]:not([data-author])';

// One client for all group popovers, so its cache stops repeated requests when a page
// mentions the same group more than once.
let apolloProvider;

function getApolloProvider() {
  if (!apolloProvider) {
    apolloProvider = new VueApollo({ defaultClient: createDefaultClient() });
  }

  return apolloProvider;
}

function launchPopover(el) {
  if (el.groupPopover) return;

  // Give the group name to the popover, and stop the native tooltip.
  const groupName = el.getAttribute('title') || '';
  el.setAttribute('title', '');

  // A detached element is enough: GlPopover portals its markup into `document.body`.
  el.groupPopover = initVueApp({
    el: document.createElement('div'),
    name: 'GroupPopoverRoot',
    component: GroupPopover,
    props: {
      target: el,
      groupId: el.dataset.group,
      groupName,
      show: true,
      placement: el.dataset.placement || 'top',
      container: el.parentNode?.id || null,
    },
    apolloProvider: getApolloProvider(),
  });
}

const lazyLaunchPopover = debounce((event) => {
  const el = event.target?.closest?.(groupPopoverSelector);
  if (el) {
    launchPopover(el);
  }
}, USER_POPOVER_DELAY);

let hasAddedLazyPopovers = false;

export default function addGroupPopovers() {
  // Like user popovers, these need requests that anonymous users cannot always make.
  if (window.gon?.current_user_id && !hasAddedLazyPopovers) {
    document.addEventListener('mouseover', lazyLaunchPopover);
    document.addEventListener('focusin', lazyLaunchPopover);
    hasAddedLazyPopovers = true;
  }
}
