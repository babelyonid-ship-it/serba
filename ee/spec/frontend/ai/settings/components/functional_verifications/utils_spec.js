import { getModelConfigurationPath } from 'ee/ai/settings/components/functional_verifications/utils';

describe('getModelConfigurationPath', () => {
  describe('when a path is given', () => {
    it('returns the features route', () => {
      expect(getModelConfigurationPath('/admin/gitlab_duo/model_selection')).toBe(
        '/admin/gitlab_duo/model_selection/features',
      );
    });
  });

  describe('when no path is given', () => {
    it('returns an empty string', () => {
      expect(getModelConfigurationPath('')).toBe('');
    });
  });
});
