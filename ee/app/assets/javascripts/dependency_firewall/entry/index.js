import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import EntryApp from './components/entry_app.vue';

export const initDependencyFirewallEntry = (el) => {
  if (!el) return null;

  return initVueApp({
    el,
    name: 'DependencyFirewallEntryRoot',
    component: EntryApp,
  });
};
