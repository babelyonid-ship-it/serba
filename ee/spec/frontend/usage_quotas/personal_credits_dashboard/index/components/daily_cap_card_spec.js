import { GlProgressBar } from '@gitlab/ui';
import DailyCapCard from 'ee/usage_quotas/personal_credits_dashboard/index/components/daily_cap_card.vue';
import { mountExtended } from 'helpers/vue_test_utils_helper';

describe('DailyCapCard', () => {
  /** @type {import('helpers/vue_test_utils_helper').ExtendedWrapper} */
  let wrapper;

  const createComponent = ({ props = {} } = {}) => {
    wrapper = mountExtended(DailyCapCard, {
      propsData: { creditsUsed: 12.5, limit: 50, ...props },
    });
  };

  const findUsage = () => wrapper.findByTestId('daily-cap-usage');
  const findProgressBar = () => wrapper.findComponent(GlProgressBar);

  describe('when usage is below the cap', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the credits used today against the cap', () => {
      expect(findUsage().text()).toBe('12.50 / 50 credits');
    });

    it('renders the title and the reset hint', () => {
      expect(wrapper.text()).toContain('Credits used today');
      expect(wrapper.text()).toContain('Daily cap. Resets at 00:00 UTC.');
    });

    it('fills the progress bar with the share of the cap used', () => {
      expect(findProgressBar().props('value')).toBe(25);
    });

    it('uses the default progress bar variant', () => {
      expect(findProgressBar().props('variant')).toBe('default');
    });

    it('gives the progress bar an accessible name', () => {
      expect(wrapper.findByRole('progressbar', { name: 'Daily cap used' }).exists()).toBe(true);
    });
  });

  describe.each([
    ['usage is at the cap', { creditsUsed: 50, limit: 50 }],
    ['usage is over the cap', { creditsUsed: 60, limit: 50 }],
    ['the cap is zero', { creditsUsed: 0, limit: 0 }],
  ])('when %s', (_, props) => {
    beforeEach(() => {
      createComponent({ props });
    });

    it('fills the progress bar completely', () => {
      expect(findProgressBar().props('value')).toBe(100);
    });

    it('uses the danger progress bar variant', () => {
      expect(findProgressBar().props('variant')).toBe('danger');
    });
  });

  describe('when the cap is zero', () => {
    beforeEach(() => {
      createComponent({ props: { creditsUsed: 0, limit: 0 } });
    });

    it('says the user cannot use GitLab Credits, because the daily reset never unblocks them', () => {
      expect(wrapper.text()).toContain(
        'Daily cap is 0, so you cannot use GitLab Credits in this group.',
      );
      expect(wrapper.text()).not.toContain('Resets at 00:00 UTC.');
    });
  });

  describe('usage text', () => {
    it.each([
      [1500, 2000, '1.5k / 2k credits'],
      [0, 0, '0 / 0 credits'],
      [0.5, 1, '0.50 / 1 credit'],
    ])('renders %s credits used of a %s cap as "%s"', (creditsUsed, limit, expected) => {
      createComponent({ props: { creditsUsed, limit } });

      expect(findUsage().text()).toBe(expected);
    });
  });
});
