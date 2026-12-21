import { GlButton } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import ScannerHeader from 'ee/security_orchestration/components/policy_editor/scan_result/rule/scanners/scanner_header.vue';
import DefaultRuleBadge from 'ee/security_orchestration/components/policy_editor/scan_result/rule/scanners/default_rule_badge.vue';

describe('ScannerHeader', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(ScannerHeader, {
      propsData: {
        title: 'Test Scanner Rule',
        visible: true,
        ...props,
      },
    });
  };

  const findCollapseButton = () => wrapper.findAllComponents(GlButton).at(0);
  const findRemoveButton = () => wrapper.findComponentByTestId('remove-scanner');
  const findTitle = () => wrapper.find('h5');
  const findDefaultRuleBadge = () => wrapper.findComponent(DefaultRuleBadge);

  describe('rendering', () => {
    it('renders the title', () => {
      createComponent();

      expect(findTitle().text()).toBe('Test Scanner Rule');
    });

    it('renders the collapse button', () => {
      createComponent();

      expect(findCollapseButton().exists()).toBe(true);
    });

    it('does not render remove button by default', () => {
      createComponent();

      expect(findRemoveButton().exists()).toBe(false);
    });

    describe('when showRemoveButton is true', () => {
      beforeEach(() => {
        createComponent({ showRemoveButton: true });
      });

      it('renders remove button', () => {
        expect(findRemoveButton().exists()).toBe(true);
        expect(findRemoveButton().props('icon')).toBe('remove');
        expect(findRemoveButton().props('category')).toBe('tertiary');
      });
    });
  });

  describe('collapse icon', () => {
    describe('when visible is true', () => {
      beforeEach(() => {
        createComponent({ visible: true });
      });

      it('shows chevron-up icon', () => {
        expect(findCollapseButton().props('icon')).toBe('chevron-up');
      });
    });

    describe('when visible is false', () => {
      beforeEach(() => {
        createComponent({ visible: false });
      });

      it('shows chevron-down icon', () => {
        expect(findCollapseButton().props('icon')).toBe('chevron-down');
      });
    });
  });

  describe('margin class', () => {
    describe('when visible is true', () => {
      beforeEach(() => {
        createComponent({ visible: true });
      });

      it('adds bottom margin', () => {
        expect(wrapper.find('div').classes()).toContain('gl-mb-3');
      });
    });

    describe('when visible is false', () => {
      beforeEach(() => {
        createComponent({ visible: false });
      });

      it('does not add bottom margin', () => {
        expect(wrapper.find('div').classes()).not.toContain('gl-mb-3');
      });
    });
  });

  describe('events', () => {
    describe('when collapse button is clicked', () => {
      beforeEach(() => {
        createComponent();
      });

      it('emits toggle event', () => {
        findCollapseButton().vm.$emit('click');

        expect(wrapper.emitted('toggle')).toHaveLength(1);
      });
    });

    describe('when remove button is clicked', () => {
      beforeEach(() => {
        createComponent({ showRemoveButton: true });
      });

      it('emits remove event', () => {
        findRemoveButton().vm.$emit('click');

        expect(wrapper.emitted('remove')).toHaveLength(1);
      });
    });
  });

  describe('default rule badge', () => {
    describe('when showDefaultRuleBadge is false', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not render', () => {
        expect(findDefaultRuleBadge().exists()).toBe(false);
      });
    });

    describe('when showDefaultRuleBadge is true and isDefaultConfiguration is true', () => {
      beforeEach(() => {
        createComponent({ showDefaultRuleBadge: true, isDefaultConfiguration: true });
      });

      it('renders', () => {
        expect(findDefaultRuleBadge().exists()).toBe(true);
        expect(findDefaultRuleBadge().props('isDefaultConfiguration')).toBe(true);
      });
    });

    describe('when showDefaultRuleBadge is true and isDefaultConfiguration is false', () => {
      beforeEach(() => {
        createComponent({ showDefaultRuleBadge: true, isDefaultConfiguration: false });
      });

      it('renders', () => {
        expect(findDefaultRuleBadge().exists()).toBe(true);
        expect(findDefaultRuleBadge().props('isDefaultConfiguration')).toBe(false);
      });
    });

    describe('when badge emits reset', () => {
      beforeEach(() => {
        createComponent({ showDefaultRuleBadge: true, isDefaultConfiguration: false });
      });

      it('emits reset event', () => {
        findDefaultRuleBadge().vm.$emit('reset');

        expect(wrapper.emitted('reset')).toHaveLength(1);
      });
    });
  });
});
