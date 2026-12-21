import { GlBadge } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import StatusBadge from '~/issuable/components/status_badge.vue';

describe('StatusBadge component', () => {
  let wrapper;

  const mountComponent = ({ props = {}, features = {} } = {}) => {
    wrapper = shallowMount(StatusBadge, {
      propsData: {
        ...props,
      },
      provide: {
        glFeatures: {
          showMergeRequestStatusDraft: false,
          ...features,
        },
      },
    });
  };

  const findBadge = () => wrapper.findComponent(GlBadge);

  describe.each`
    issuableType       | badgeText   | state       | badgeVariant
    ${'merge_request'} | ${'Open'}   | ${'opened'} | ${'success'}
    ${'merge_request'} | ${'Closed'} | ${'closed'} | ${'danger'}
    ${'merge_request'} | ${'Merged'} | ${'merged'} | ${'info'}
    ${'issue'}         | ${'Open'}   | ${'opened'} | ${'success'}
    ${'issue'}         | ${'Closed'} | ${'closed'} | ${'info'}
    ${'epic'}          | ${'Open'}   | ${'opened'} | ${'success'}
    ${'epic'}          | ${'Closed'} | ${'closed'} | ${'info'}
  `(
    'when issuableType=$issuableType and state=$state',
    ({ issuableType, badgeText, state, badgeVariant }) => {
      beforeEach(() => {
        mountComponent({ props: { state, issuableType } });
      });

      it(`renders badge with text '${badgeText}'`, () => {
        expect(findBadge().text()).toBe(badgeText);
      });

      it(`sets badge variant as '${badgeVariant}`, () => {
        expect(findBadge().props('variant')).toBe(badgeVariant);
      });

      it('does not set a badge icon', () => {
        expect(findBadge().props('icon')).toBeNull();
      });
    },
  );

  describe('when MR is open and is a draft', () => {
    beforeEach(() => {
      mountComponent({
        props: {
          issuableType: 'merge_request',
          state: 'opened',
          isDraft: true,
        },
        features: {
          showMergeRequestStatusDraft: true,
        },
      });
    });

    it('renders Draft badge', () => {
      expect(findBadge().props('variant')).toBe('warning');
      expect(findBadge().text()).toBe('Draft');
    });
  });
});
