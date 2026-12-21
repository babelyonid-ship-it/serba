import {
  getDiscussionPositions,
  isFileDiscussion,
  isImageDiscussion,
  isLineDiscussion,
  positionMatchesDiffRefs,
  positionMatchesFilePath,
  positionMatchesLine,
  findApplicablePosition,
  discussionMatchesLinePosition,
} from '~/rapid_diffs/utils/discussion_position';

describe('discussion_position utils', () => {
  const diffRefs = { base_sha: 'base', head_sha: 'head', start_sha: 'start' };
  const otherRefs = { base_sha: 'x', head_sha: 'y', start_sha: 'z' };
  const pos = (overrides = {}) => ({
    old_path: 'a.js',
    new_path: 'a.js',
    old_line: 5,
    new_line: 10,
    ...diffRefs,
    ...overrides,
  });

  describe('getDiscussionPositions', () => {
    it('yields original_position, position, and positions in order', () => {
      const orig = pos({ old_line: 1 });
      const current = pos({ old_line: 2 });
      const extra = pos({ old_line: 3 });

      const result = [
        ...getDiscussionPositions({
          original_position: orig,
          position: current,
          positions: [extra],
        }),
      ];

      expect(result).toEqual([orig, current, extra]);
    });

    it('skips missing fields', () => {
      const current = pos();

      expect([...getDiscussionPositions({ position: current })]).toEqual([current]);
    });

    it('yields nothing for empty discussion', () => {
      expect([...getDiscussionPositions({})]).toEqual([]);
    });
  });

  describe('positionMatchesDiffRefs', () => {
    describe('when all three SHAs match', () => {
      let result;

      beforeEach(() => {
        result = positionMatchesDiffRefs(pos(), diffRefs);
      });

      it('returns true', () => {
        expect(result).toBe(true);
      });
    });

    describe.each(['base_sha', 'head_sha', 'start_sha'])('when %s differs', (key) => {
      it('returns false', () => {
        expect(positionMatchesDiffRefs(pos({ [key]: 'mismatch' }), diffRefs)).toBe(false);
      });
    });
  });

  describe('positionMatchesFilePath', () => {
    describe('when both paths match', () => {
      let result;

      beforeEach(() => {
        result = positionMatchesFilePath(pos(), { oldPath: 'a.js', newPath: 'a.js' });
      });

      it('returns true', () => {
        expect(result).toBe(true);
      });
    });

    describe.each([
      ['old_path', { oldPath: 'b.js', newPath: 'a.js' }],
      ['new_path', { oldPath: 'a.js', newPath: 'b.js' }],
    ])('when %s differs', (_, paths) => {
      it('returns false', () => {
        expect(positionMatchesFilePath(pos(), paths)).toBe(false);
      });
    });
  });

  describe('positionMatchesLine', () => {
    const linePos = { oldPath: 'a.js', newPath: 'a.js', oldLine: 5, newLine: 10 };

    describe('when paths and lines match', () => {
      let result;

      beforeEach(() => {
        result = positionMatchesLine(pos(), linePos);
      });

      it('returns true', () => {
        expect(result).toBe(true);
      });
    });

    describe.each([
      ['old_line', { old_line: 99 }],
      ['new_line', { new_line: 99 }],
      ['old_path', { old_path: 'b.js' }],
      ['new_path', { new_path: 'b.js' }],
    ])('when %s differs', (_, override) => {
      it('returns false', () => {
        expect(positionMatchesLine(pos(override), linePos)).toBe(false);
      });
    });
  });

  describe.each([
    ['isFileDiscussion', isFileDiscussion, 'file'],
    ['isLineDiscussion', isLineDiscussion, 'text'],
    ['isImageDiscussion', isImageDiscussion, 'image'],
  ])('%s', (_, fn, type) => {
    it(`returns true for position_type ${type}`, () => {
      expect(fn({ position: { position_type: type } })).toBe(true);
    });

    it('returns false otherwise', () => {
      expect(fn({ position: { position_type: 'other' } })).toBe(false);
      expect(fn({})).toBe(false);
    });
  });

  describe('findApplicablePosition', () => {
    it.each([
      ['original_position', { original_position: pos(), position: pos(otherRefs) }],
      ['position', { original_position: pos(otherRefs), position: pos() }],
      [
        'positions array',
        { original_position: pos(otherRefs), position: pos(otherRefs), positions: [pos()] },
      ],
    ])('returns a match from %s', (_, discussion) => {
      expect(positionMatchesDiffRefs(findApplicablePosition(discussion, diffRefs), diffRefs)).toBe(
        true,
      );
    });

    describe('when no position matches', () => {
      let result;

      beforeEach(() => {
        result = findApplicablePosition(
          { original_position: pos(otherRefs), position: pos(otherRefs) },
          diffRefs,
        );
      });

      it('returns undefined', () => {
        expect(result).toBeUndefined();
      });
    });
  });

  describe('discussionMatchesLinePosition', () => {
    const linePos = { oldPath: 'a.js', newPath: 'a.js', oldLine: 5, newLine: 10 };

    it.each([
      ['matches current position', { position: pos() }, true],
      [
        'matches via original_position',
        { original_position: pos(), position: pos(otherRefs) },
        true,
      ],
      ['matches via positions array', { position: pos(otherRefs), positions: [pos()] }, true],
      ['rejects wrong SHAs', { position: pos(otherRefs) }, false],
      ['rejects wrong line', { position: pos({ old_line: 99 }) }, false],
    ])('%s', (_, discussion, expected) => {
      expect(discussionMatchesLinePosition(discussion, linePos, diffRefs)).toBe(expected);
    });

    describe('when no diffRefs are given', () => {
      let result;

      beforeEach(() => {
        result = discussionMatchesLinePosition({ position: pos(otherRefs) }, linePos);
      });

      it('ignores SHAs', () => {
        expect(result).toBe(true);
      });
    });
  });
});
