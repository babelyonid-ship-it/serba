import { GlFormTextarea } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import NameListTextarea from 'ee/security_orchestration/components/policy_editor/dependency_firewall/rule/name_list_textarea.vue';

describe('NameListTextarea', () => {
  let wrapper;

  const createWrapper = (props = {}) => {
    wrapper = shallowMountExtended(NameListTextarea, {
      propsData: { items: [], placeholder: 'Add a name', ...props },
    });
  };

  const findTextarea = () => wrapper.findComponent(GlFormTextarea);

  it('renders the current items joined by newlines', () => {
    createWrapper({ items: ['MIT', 'GPL-3.0'] });
    expect(findTextarea().props('value')).toBe('MIT\nGPL-3.0');
  });

  describe('when wrapper is empty', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('emits input with a trimmed, deduplicated, non-empty array on change', () => {
      findTextarea().vm.$emit('input', 'MIT, GPL-3.0\n\nMIT ');
      expect(wrapper.emitted('input')).toEqual([[['MIT', 'GPL-3.0']]]);
    });

    it('does not clobber in-progress typing when the parent echoes the emitted items back', async () => {
      findTextarea().vm.$emit('input', 'MIT, ');
      await wrapper.setProps({ items: ['MIT'] });

      expect(findTextarea().props('value')).toBe('MIT, ');
    });
  });

  describe('when the items change from outside', () => {
    beforeEach(async () => {
      createWrapper({ items: ['MIT'] });
      await wrapper.setProps({ items: ['GPL-3.0', 'MIT'] });
    });

    it('shows the new items', () => {
      expect(findTextarea().props('value')).toBe('GPL-3.0\nMIT');
    });
  });

  describe('while an edit is waiting to be emitted', () => {
    beforeAll(() => {
      global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = 100;
    });

    afterAll(() => {
      delete global.JEST_DEBOUNCE_THROTTLE_TIMEOUT;
    });

    beforeEach(() => {
      createWrapper({ items: ['MIT'] });
      findTextarea().vm.$emit('input', 'MIT\nApache-2.0');
    });

    describe('when the parent passes the same items again', () => {
      beforeEach(async () => {
        await wrapper.setProps({ items: ['MIT'] });
      });

      it('keeps the typed text', () => {
        expect(findTextarea().props('value')).toBe('MIT\nApache-2.0');
      });

      it('still emits the typed items', () => {
        jest.runAllTimers();

        expect(wrapper.emitted('input')).toEqual([[['MIT', 'Apache-2.0']]]);
      });
    });

    describe('when the items change from outside', () => {
      beforeEach(async () => {
        await wrapper.setProps({ items: ['GPL-3.0'] });
      });

      it('shows the new items', () => {
        expect(findTextarea().props('value')).toBe('GPL-3.0');
      });

      it('drops the pending edit', () => {
        jest.runAllTimers();

        expect(wrapper.emitted('input')).toBeUndefined();
      });
    });
  });

  describe('after the items change from outside and a new edit is waiting', () => {
    beforeAll(() => {
      global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = 100;
    });

    afterAll(() => {
      delete global.JEST_DEBOUNCE_THROTTLE_TIMEOUT;
    });

    beforeEach(async () => {
      createWrapper({ items: ['MIT'] });
      await wrapper.setProps({ items: ['GPL-3.0'] });
      findTextarea().vm.$emit('input', 'GPL-3.0\nMIT');
      await wrapper.setProps({ items: ['GPL-3.0'] });
    });

    it('keeps the typed text when the parent passes the new items again', () => {
      expect(findTextarea().props('value')).toBe('GPL-3.0\nMIT');
    });
  });
});
