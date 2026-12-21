import { showBlameButton, isUsingLfs } from '~/repository/utils/storage_info_utils';

describe('storage_info_utils', () => {
  describe('showBlameButton', () => {
    describe('when file is not externally stored', () => {
      let blobInfo;

      beforeEach(() => {
        blobInfo = {
          storedExternally: false,
          externalStorage: null,
        };
      });

      it('returns true', () => {
        expect(showBlameButton(blobInfo)).toBe(true);
      });
    });

    describe('when file is externally stored', () => {
      let blobInfo;

      beforeEach(() => {
        blobInfo = {
          storedExternally: true,
          externalStorage: 'something',
        };
      });

      it('returns false', () => {
        expect(showBlameButton(blobInfo)).toBe(false);
      });
    });

    describe('when file is stored in LFS', () => {
      let blobInfo;

      beforeEach(() => {
        blobInfo = {
          storedExternally: true,
          externalStorage: 'lfs',
        };
      });

      it('returns false', () => {
        expect(showBlameButton(blobInfo)).toBe(false);
      });
    });
  });

  describe('isUsingLfs', () => {
    describe('when file is stored externally in LFS', () => {
      let blobInfo;

      beforeEach(() => {
        blobInfo = {
          storedExternally: true,
          externalStorage: 'lfs',
        };
      });

      it('returns true', () => {
        expect(isUsingLfs(blobInfo)).toBe(true);
      });
    });

    describe('when file is not stored externally', () => {
      let blobInfo;

      beforeEach(() => {
        blobInfo = {
          storedExternally: false,
          externalStorage: null,
        };
      });

      it('returns false', () => {
        expect(isUsingLfs(blobInfo)).toBe(false);
      });
    });

    describe('when file is stored externally but not in LFS', () => {
      let blobInfo;

      beforeEach(() => {
        blobInfo = {
          storedExternally: true,
          externalStorage: 'other',
        };
      });

      it('returns false', () => {
        expect(isUsingLfs(blobInfo)).toBe(false);
      });
    });
  });

  // Testing edge cases
  describe('edge cases', () => {
    it('handles undefined blobInfo properties', () => {
      const blobInfo = {
        storedExternally: undefined,
        externalStorage: undefined,
      };

      expect(showBlameButton(blobInfo)).toBe(true);
      expect(isUsingLfs(blobInfo)).toBe(false);
    });

    it('handles empty blobInfo object', () => {
      const blobInfo = {};

      expect(showBlameButton(blobInfo)).toBe(true);
      expect(isUsingLfs(blobInfo)).toBe(false);
    });
  });
});
