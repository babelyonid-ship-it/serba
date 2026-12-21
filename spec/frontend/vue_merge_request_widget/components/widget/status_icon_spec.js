import { GlIcon } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import StatusIcon from '~/vue_merge_request_widget/components/widget/status_icon.vue';
import { EXTENSION_ICON_NAMES } from '~/vue_merge_request_widget/constants';

describe('StatusIcon', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = shallowMount(StatusIcon, { propsData: props });
  };

  const findIcon = () => wrapper.findComponent(GlIcon);

  it('labels the failed status icon as "Failed"', () => {
    createComponent({ iconName: 'failed' });

    expect(findIcon().props('ariaLabel')).toBe('Failed');
  });

  it('does not label a severity icon', () => {
    createComponent({ iconName: 'severityCritical' });

    expect(findIcon().props('ariaLabel')).toBeUndefined();
  });

  it.each(Object.keys(EXTENSION_ICON_NAMES).filter((iconName) => !iconName.startsWith('severity')))(
    'labels the %s status icon',
    (iconName) => {
      createComponent({ iconName });

      expect(findIcon().props('ariaLabel')).toEqual(expect.any(String));
    },
  );
});
