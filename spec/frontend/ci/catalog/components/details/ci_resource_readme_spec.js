import { nextTick } from 'vue';
import { GlLoadingIcon } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import CiResourceReadme from '~/ci/catalog/components/details/ci_resource_readme.vue';
import { renderGFM } from '~/behaviors/markdown/render_gfm';
import { handleLocationHash } from '~/lib/utils/common_utils';

jest.mock('~/behaviors/markdown/render_gfm');
jest.mock('~/lib/utils/common_utils');

const versionedReadmeHtml = '<h1>This is version one readme</h1>';

describe('CiResourceReadme', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(CiResourceReadme, {
      propsData: { readmeHtml: versionedReadmeHtml, ...props },
    });
  };

  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);

  describe('when loading', () => {
    beforeEach(() => {
      createComponent({ isLoading: true });
    });

    it('renders only a loading icon', () => {
      expect(findLoadingIcon().exists()).toBe(true);
      expect(wrapper.html()).not.toContain(versionedReadmeHtml);
    });

    it('does not render GFM', async () => {
      await nextTick();

      expect(renderGFM).not.toHaveBeenCalled();
    });
  });

  describe('when loaded', () => {
    beforeEach(async () => {
      createComponent();
      await nextTick();
    });

    it('renders a versioned readme', () => {
      expect(findLoadingIcon().exists()).toBe(false);
      expect(wrapper.html()).toContain(versionedReadmeHtml);
    });

    it('calls `renderGFM` to ensure that all gitlab-flavoured markdown is rendered on the README', () => {
      expect(renderGFM).toHaveBeenCalledWith(
        expect.objectContaining({
          innerHTML: expect.stringContaining(versionedReadmeHtml),
        }),
      );
    });

    it('handles the URL hash', () => {
      expect(handleLocationHash).toHaveBeenCalled();
    });
  });

  describe('when loading finishes', () => {
    it('renders GFM on the loaded readme', async () => {
      createComponent({ isLoading: true });
      await nextTick();

      await wrapper.setProps({ isLoading: false });
      await nextTick();

      expect(renderGFM).toHaveBeenCalledTimes(1);
    });
  });

  describe('when there is no readme', () => {
    beforeEach(async () => {
      createComponent({ readmeHtml: null });
      await nextTick();
    });

    it('does not handle the URL hash', () => {
      expect(handleLocationHash).not.toHaveBeenCalled();
    });
  });
});
