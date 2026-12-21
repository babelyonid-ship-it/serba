import { mount } from '@vue/test-utils';
import { GlIcon } from '@gitlab/ui';
import StorageTypeIcon from '~/usage_quotas/storage/project/components/storage_type_icon.vue';

describe('StorageTypeIcon', () => {
  /** @type {import('@vue/test-utils').Wrapper} */
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = mount(StorageTypeIcon, {
      propsData: {
        ...props,
      },
    });
  };

  const findGlIcon = () => wrapper.findComponent(GlIcon);

  describe('rendering icon', () => {
    describe.each`
      expected                     | provided
      ${'doc-image'}               | ${'lfsObjects'}
      ${'snippet'}                 | ${'snippets'}
      ${'infrastructure-registry'} | ${'repository'}
      ${'package'}                 | ${'packages'}
      ${'disk'}                    | ${'wiki'}
      ${'disk'}                    | ${'anything-else'}
    `('when name prop is $provided', ({ expected, provided }) => {
      beforeEach(() => {
        createComponent({ name: provided });
      });

      it('renders the expected icon', () => {
        expect(findGlIcon().props('name')).toBe(expected);
      });
    });
  });
});
