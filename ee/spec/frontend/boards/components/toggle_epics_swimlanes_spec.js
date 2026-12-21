import { GlToggle } from '@gitlab/ui';
import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';

import ToggleEpicsSwimlanes from 'ee/boards/components/toggle_epics_swimlanes.vue';

describe('ToggleEpicsSwimlanes', () => {
  let wrapper;

  const findToggle = () => wrapper.findComponent(GlToggle);

  const createComponent = ({ isSwimlanesOn = false } = {}) => {
    wrapper = shallowMountExtended(ToggleEpicsSwimlanes, {
      propsData: {
        isSwimlanesOn,
      },
      stubs: {
        GlToggle,
      },
    });
  };

  beforeEach(() => {
    createComponent({ isSwimlanesOn: true });
  });

  it('renders the toggle on', () => {
    expect(findToggle().props('value')).toBe(true);
  });

  describe('when props are changed', () => {
    beforeEach(async () => {
      wrapper.setProps({ isSwimlanesOn: false });
      await nextTick();
    });

    it('maintains state', () => {
      expect(findToggle().props('value')).toBe(false);
    });
  });
});
