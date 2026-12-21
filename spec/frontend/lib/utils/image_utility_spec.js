import { isImageLoaded } from '~/lib/utils/image_utility';

describe('imageUtility', () => {
  describe('isImageLoaded', () => {
    it('should return false for an image that is not complete', () => {
      const element = {
        complete: false,
        naturalHeight: 100,
      };

      expect(isImageLoaded(element)).toEqual(false);
    });

    it('should return false for an image with naturalHeight = 0', () => {
      const element = {
        complete: true,
        naturalHeight: 0,
      };

      expect(isImageLoaded(element)).toEqual(false);
    });

    it('should return true for a complete image with naturalHeight != 0', () => {
      const element = {
        complete: true,
        naturalHeight: 100,
      };

      expect(isImageLoaded(element)).toEqual(true);
    });
  });
});
