import { GlModal, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import RefUntrackingConfirmation from '~/security_configuration/components/ref_untracking_confirmation.vue';
import { createTrackedRef } from '../mock_data';

describe('RefUntrackingConfirmation component', () => {
  let wrapper;

  const createComponent = ({ refToUntrack = createTrackedRef() } = {}) => {
    wrapper = shallowMountExtended(RefUntrackingConfirmation, {
      propsData: { refToUntrack },
    });
  };

  const findModal = () => wrapper.findComponent(GlModal);
  const findVulnerabilityWarning = () => wrapper.findComponent(GlSprintf);

  describe('modal rendering', () => {
    beforeEach(() => {
      createComponent();
    });

    describe.each([null, createTrackedRef()])('with refToUntrack set to "%s"', (refToUntrack) => {
      beforeEach(() => {
        createComponent({ refToUntrack });
      });

      it('renders a "GlModal" with correct visibility', () => {
        expect(findModal().props('visible')).toBe(refToUntrack !== null);
      });
    });

    it.each`
      refType   | expectedTitle
      ${'HEAD'} | ${'Remove tracking for branch'}
      ${'TAG'}  | ${'Remove tracking for tag'}
    `('displays the correct title for ref of type "$refType"', ({ refType, expectedTitle }) => {
      createComponent({ refToUntrack: createTrackedRef({ refType }) });

      expect(findModal().props('title')).toBe(expectedTitle);
    });
  });

  describe('vulnerability warning', () => {
    describe('when vulnerabilitiesCount is 0', () => {
      beforeEach(() => {
        createComponent({ refToUntrack: createTrackedRef({ vulnerabilitiesCount: 0 }) });
      });

      it('does not show the warning', () => {
        expect(findVulnerabilityWarning().exists()).toBe(false);
      });
    });

    describe('when vulnerabilitiesCount is greater than 0', () => {
      beforeEach(() => {
        createComponent({ refToUntrack: createTrackedRef({ vulnerabilitiesCount: 5 }) });
      });

      it('shows the warning', () => {
        expect(findVulnerabilityWarning().exists()).toBe(true);
        expect(findVulnerabilityWarning().attributes('message')).toContain('%{count}');
      });
    });
  });

  describe('user interactions', () => {
    beforeEach(() => {
      createComponent();
    });

    describe('when primary action is triggered', () => {
      beforeEach(() => {
        const refToUntrack = createTrackedRef({ id: 'gid://gitlab/TrackedRef/123' });
        createComponent({ refToUntrack });
        findModal().vm.$emit('primary');
      });

      it('emits "confirm" event with correct payload', () => {
        expect(wrapper.emitted('confirm')).toHaveLength(1);
        expect(wrapper.emitted('confirm')[0]).toEqual([
          {
            refId: 'gid://gitlab/TrackedRef/123',
          },
        ]);
      });
    });

    describe('when modal is hidden', () => {
      beforeEach(() => {
        findModal().vm.$emit('hidden');
      });

      it('emits "cancel" event', () => {
        expect(wrapper.emitted('cancel')).toHaveLength(1);
      });
    });
  });
});
