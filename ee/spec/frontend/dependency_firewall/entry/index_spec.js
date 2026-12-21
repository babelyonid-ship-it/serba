import { createWrapper } from '@vue/test-utils';
import { initDependencyFirewallEntry } from 'ee/dependency_firewall/entry';
import EntryApp from 'ee/dependency_firewall/entry/components/entry_app.vue';

describe('initDependencyFirewallEntry', () => {
  afterEach(() => {
    document.body.innerHTML = '';
  });

  describe('without a mount element', () => {
    it('returns null', () => {
      expect(initDependencyFirewallEntry(null)).toBe(null);
    });
  });

  describe('with a mount element', () => {
    let wrapper;

    beforeEach(() => {
      const el = document.createElement('div');
      document.body.appendChild(el);

      wrapper = createWrapper(initDependencyFirewallEntry(el));
    });

    it('mounts the entry app', () => {
      expect(wrapper.findComponent(EntryApp).exists()).toBe(true);
    });
  });
});
