import { GlAlert, GlSprintf } from '@gitlab/ui';
import FutureDatedLicenseAlert from 'ee/admin/subscriptions/show/components/future_dated_license_alert.vue';
import { useFakeDate } from 'helpers/fake_date';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { subscriptionFutureHistory, subscriptionPastHistory } from '../mock_data';

describe('FutureDatedLicenseAlert', () => {
  // March 16th, 2021
  useFakeDate(2021, 2, 16);

  let wrapper;

  const findAlert = () => wrapper.findComponent(GlAlert);

  const createComponent = ({ subscriptionList }) => {
    wrapper = shallowMountExtended(FutureDatedLicenseAlert, {
      propsData: { subscriptionList },
      stubs: { GlSprintf },
    });
  };

  describe('without a future-dated license', () => {
    it.each([
      ['no subscriptions', []],
      ['only past subscriptions', subscriptionPastHistory],
      ['a subscription that starts today', [{ startsAt: '2021-03-16' }]],
    ])('does not render the alert with %s', (_, subscriptionList) => {
      createComponent({ subscriptionList });

      expect(findAlert().exists()).toBe(false);
    });
  });

  describe('with a future-dated license', () => {
    beforeEach(() => {
      createComponent({
        subscriptionList: [...subscriptionFutureHistory, ...subscriptionPastHistory],
      });
    });

    it('renders a non-dismissible info alert', () => {
      expect(findAlert().props()).toMatchObject({
        title: 'You have a future dated license',
        dismissible: false,
        variant: 'info',
      });
    });

    it('shows the license start date', () => {
      expect(findAlert().text()).toBe(
        'You have added a license that activates on 2022-03-11. Please see the subscription history table below for more details.',
      );
    });
  });

  describe('with several future-dated licenses', () => {
    it('shows the earliest start date', () => {
      createComponent({
        subscriptionList: [
          { startsAt: '2022-03-11' },
          { startsAt: '2021-06-01' },
          { startsAt: '2021-09-01' },
          ...subscriptionPastHistory,
        ],
      });

      expect(findAlert().text()).toContain('activates on 2021-06-01.');
    });
  });
});
