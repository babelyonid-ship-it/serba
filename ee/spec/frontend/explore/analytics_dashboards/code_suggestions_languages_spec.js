import { getLanguageDisplayName } from 'ee/explore/analytics_dashboards/code_suggestions_languages';

describe('Code Suggestions Languages', () => {
  describe('getLanguageDisplayName', () => {
    describe('when matching by language ID', () => {
      it('returns correct display', () => {
        expect(getLanguageDisplayName('js')).toBe('JavaScript');
      });
    });

    describe('when matching by file extension', () => {
      it('returns correct display name', () => {
        expect(getLanguageDisplayName('h')).toBe('C++');
      });
    });

    it('returns language ID as-is if it does not return a match', () => {
      expect(getLanguageDisplayName('unknown')).toBe('unknown');
    });

    describe.each([null, undefined, ''])('when languageId=`%s`', (languageId) => {
      it('returns `null`', () => {
        expect(getLanguageDisplayName(languageId)).toBeNull();
      });
    });
  });
});
