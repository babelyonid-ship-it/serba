import { GlLink } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import CiIcon from '~/vue_shared/components/ci_icon/ci_icon.vue';
import CiItemPresenter from '~/glql/components/presenters/ci_item.vue';
import { MOCK_JOB, MOCK_PIPELINE } from '../../mock_data';

describe('CiItemPresenter', () => {
  const createWrapper = (data) => shallowMountExtended(CiItemPresenter, { propsData: { data } });

  describe('link rendering', () => {
    it('renders a link using webPath', () => {
      const wrapper = createWrapper(MOCK_JOB);
      const link = wrapper.findComponent(GlLink);

      expect(link.attributes('href')).toBe(MOCK_JOB.webPath);
    });

    it('renders a link using path as fallback', () => {
      const wrapper = createWrapper(MOCK_PIPELINE);
      const link = wrapper.findComponent(GlLink);

      expect(link.attributes('href')).toBe(MOCK_PIPELINE.path);
    });

    describe('when no URL is available', () => {
      let wrapper;

      beforeEach(() => {
        wrapper = createWrapper({ __typename: 'CiJob', name: 'test' });
      });

      it('renders a span', () => {
        expect(wrapper.findComponent(GlLink).exists()).toBe(false);
        expect(wrapper.text()).toContain('test');
      });
    });
  });

  describe('label', () => {
    describe('when both id and name are present', () => {
      let wrapper;

      beforeEach(() => {
        wrapper = createWrapper(MOCK_JOB);
      });

      it('shows id and name', () => {
        expect(wrapper.text()).toContain(`#${MOCK_JOB.id}: ${MOCK_JOB.name}`);
      });
    });

    describe('when id is missing', () => {
      let wrapper;

      beforeEach(() => {
        wrapper = createWrapper({ __typename: 'CiJob', name: 'test', webPath: '/test' });
      });

      it('shows only name', () => {
        expect(wrapper.text()).toBe('test');
      });
    });

    describe('when name is missing', () => {
      let wrapper;

      beforeEach(() => {
        wrapper = createWrapper({ __typename: 'CiJob', id: 123, webPath: '/test' });
      });

      it('shows only id', () => {
        expect(wrapper.text()).toBe('#123');
      });
    });
  });

  describe('status icon', () => {
    describe('when status is present', () => {
      let ciIcon;

      beforeEach(() => {
        const wrapper = createWrapper(MOCK_JOB);
        ciIcon = wrapper.findComponent(CiIcon);
      });

      it('renders CiIcon', () => {
        expect(ciIcon.exists()).toBe(true);
        expect(ciIcon.props('status')).toEqual({ icon: 'status_failed', text: 'Failed' });
      });
    });

    describe('when status is absent', () => {
      let wrapper;

      beforeEach(() => {
        wrapper = createWrapper({ __typename: 'CiJob', name: 'test', webPath: '/test' });
      });

      it('does not render CiIcon', () => {
        expect(wrapper.findComponent(CiIcon).exists()).toBe(false);
      });
    });
  });
});
