import { FEATURE_FLAGS, isFeatureFlagEnabled } from 'ee/explore/gitlab_intelligence/feature_flags';

describe('GitLab Intelligence feature flags', () => {
  describe('isFeatureFlagEnabled', () => {
    it.each(Object.values(FEATURE_FLAGS))('reads %s from the page', (flag) => {
      window.gon.features = { [flag]: true };

      expect(isFeatureFlagEnabled(flag)).toBe(true);
    });

    describe('when the page does not push the flag', () => {
      beforeEach(() => {
        window.gon.features = {};
      });

      it('is false', () => {
        expect(isFeatureFlagEnabled(FEATURE_FLAGS.ANALYTICS_DASHBOARD_THEMES)).toBe(false);
      });
    });

    describe('when the page has no flags', () => {
      beforeEach(() => {
        delete window.gon.features;
      });

      it('is false', () => {
        expect(isFeatureFlagEnabled(FEATURE_FLAGS.ANALYTICS_DASHBOARD_THEMES)).toBe(false);
      });
    });

    it('throws for a flag the app does not declare', () => {
      window.gon.features = { someOtherFlag: true };

      expect(() => isFeatureFlagEnabled('someOtherFlag')).toThrow(
        'Undeclared feature flag: someOtherFlag',
      );
    });
  });
});
