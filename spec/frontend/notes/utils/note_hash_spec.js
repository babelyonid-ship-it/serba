import { getNoteIdFromHash, discussionsContainNote } from '~/notes/utils/note_hash';
import { getLocationHash } from '~/lib/utils/url_utility';

jest.mock('~/lib/utils/url_utility');

describe('note_hash utils', () => {
  describe('getNoteIdFromHash', () => {
    describe('when hash contains note_', () => {
      beforeEach(() => {
        getLocationHash.mockReturnValue('note_123');
      });

      it('returns note ID as a string', () => {
        expect(getNoteIdFromHash()).toBe('123');
      });
    });

    describe('when hash does not start with note_', () => {
      beforeEach(() => {
        getLocationHash.mockReturnValue('diff_abc123');
      });

      it('returns null', () => {
        expect(getNoteIdFromHash()).toBeNull();
      });
    });

    describe('when hash is undefined', () => {
      beforeEach(() => {
        getLocationHash.mockReturnValue(undefined);
      });

      it('returns null', () => {
        expect(getNoteIdFromHash()).toBeNull();
      });
    });

    describe('when hash is empty', () => {
      beforeEach(() => {
        getLocationHash.mockReturnValue('');
      });

      it('returns null', () => {
        expect(getNoteIdFromHash()).toBeNull();
      });
    });

    it('returns non-numeric note ID as string', () => {
      getLocationHash.mockReturnValue('note_abc');
      expect(getNoteIdFromHash()).toBe('abc');
    });
  });

  describe('discussionsContainNote', () => {
    describe('when a discussion contains the note', () => {
      let result;

      beforeEach(() => {
        const discussions = [{ notes: [{ id: 1 }, { id: 2 }] }, { notes: [{ id: 3 }] }];
        result = discussionsContainNote(discussions, '2');
      });

      it('returns true', () => {
        expect(result).toBe(true);
      });
    });

    it('matches numeric IDs against string noteId', () => {
      const discussions = [{ notes: [{ id: 123 }] }];
      expect(discussionsContainNote(discussions, '123')).toBe(true);
    });

    it('matches string IDs against string noteId', () => {
      const discussions = [{ notes: [{ id: '456' }] }];
      expect(discussionsContainNote(discussions, '456')).toBe(true);
    });

    describe('when no discussion contains the note', () => {
      let result;

      beforeEach(() => {
        const discussions = [{ notes: [{ id: 1 }] }, { notes: [{ id: 2 }] }];
        result = discussionsContainNote(discussions, '99');
      });

      it('returns false', () => {
        expect(result).toBe(false);
      });
    });

    it('returns false for empty discussions', () => {
      expect(discussionsContainNote([], '1')).toBe(false);
    });

    it('handles discussions without notes', () => {
      const discussions = [{ notes: null }, {}];
      expect(discussionsContainNote(discussions, '1')).toBe(false);
    });
  });
});
