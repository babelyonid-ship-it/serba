import {
  buildAgeOverrideRows,
  getAgeDaysError,
  normalizeAgeDays,
  serializeAgeLimits,
  updateAgeRowDays,
  updateAgeRowEcosystems,
} from 'ee/security_orchestration/components/policy_editor/dependency_firewall/rule/age_rule_utils';

describe('age rule utilities', () => {
  describe('getAgeDaysError', () => {
    it.each([1, 3, 365])('accepts the integer %p', (value) => {
      expect(getAgeDaysError(value)).toBe('');
    });

    it.each([0, 500, 2.5, '5', '', null, undefined, true, NaN, Infinity])(
      'rejects the schema-invalid value %p',
      (value) => {
        expect(getAgeDaysError(value)).toBe('Enter a whole number of days from 1 to 365.');
      },
    );
  });

  describe('normalizeAgeDays', () => {
    it.each([
      [' 14 ', 14],
      ['2.5', 2],
      ['0', 1],
      ['-3', 1],
      ['400', 365],
      ['abc', 1],
      ['', 1],
      [null, 1],
      [undefined, 1],
      ['1e2', 100],
      ['4e2', 365],
      ['2.5e0', 2],
      ['5e-1', 1],
      [Infinity, 365],
      [-Infinity, 1],
    ])('normalizes %p to %p days', (value, expected) => {
      expect(normalizeAgeDays(value)).toBe(expected);
    });
  });

  describe('buildAgeOverrideRows', () => {
    it.each([null, undefined, []])('handles an empty denied list (%p)', (denied) => {
      expect(buildAgeOverrideRows(denied)).toEqual([]);
    });

    it('groups matching limits in first-seen order and retains unknown ecosystems and metadata', () => {
      const denied = Object.freeze([
        Object.freeze({ newer_than: 14, purl_type: 'npm', extra: 'retained' }),
        Object.freeze({ newer_than: 3 }),
        Object.freeze({ newer_than: 7, purl_type: 'maven' }),
        Object.freeze({ newer_than: 14, purl_type: 'hex' }),
      ]);

      const rows = buildAgeOverrideRows(denied);

      expect(rows).toEqual([
        { id: expect.any(String), newer_than: 14, entries: [denied[0], denied[3]] },
        { id: expect.any(String), newer_than: 7, entries: [denied[2]] },
      ]);
      expect(new Set(rows.map(({ id }) => id)).size).toBe(2);
    });

    it('keeps quoted YAML numbers distinct from numeric limits', () => {
      expect(
        buildAgeOverrideRows([
          { newer_than: '7', purl_type: 'npm' },
          { newer_than: 7, purl_type: 'maven' },
        ]),
      ).toHaveLength(2);
    });
  });

  describe('row updates', () => {
    const entry = Object.freeze({ newer_than: 7, purl_type: 'npm', extra: 'retained' });
    const row = Object.freeze({ id: 'row-1', newer_than: 7, entries: Object.freeze([entry]) });

    it('preserves existing entry properties while adding and removing ecosystems', () => {
      expect(updateAgeRowEcosystems(row, ['npm', 'maven'])).toEqual({
        id: 'row-1',
        newer_than: 7,
        entries: [entry, { newer_than: 7, purl_type: 'maven' }],
      });
      expect(updateAgeRowEcosystems(row, ['hex']).entries).toEqual([
        { newer_than: 7, purl_type: 'hex' },
      ]);
    });

    it('retains the row identity and days after clearing selections', () => {
      expect(updateAgeRowEcosystems(row, [])).toEqual({
        id: 'row-1',
        newer_than: 7,
        entries: [],
      });
    });

    it('updates all entry limits without mutating the source row', () => {
      const grouped = updateAgeRowEcosystems(row, ['npm', 'maven']);

      expect(updateAgeRowDays(grouped, 14)).toEqual({
        id: 'row-1',
        newer_than: 14,
        entries: [
          { newer_than: 14, purl_type: 'npm', extra: 'retained' },
          { newer_than: 14, purl_type: 'maven' },
        ],
      });
      expect(grouped.entries).toEqual([entry, { newer_than: 7, purl_type: 'maven' }]);
    });

    it('retains an edited limit for reselection in an empty row', () => {
      const cleared = updateAgeRowEcosystems(row, []);
      const updated = updateAgeRowDays(cleared, 14);

      expect(updateAgeRowEcosystems(updated, ['maven'])).toEqual({
        id: 'row-1',
        newer_than: 14,
        entries: [{ newer_than: 14, purl_type: 'maven' }],
      });
    });
  });

  describe('serializeAgeLimits', () => {
    it('writes global entries first and one entry per selected ecosystem without UI ids', () => {
      const denied = [
        { newer_than: 7, purl_type: 'npm', extra: 'retained' },
        { newer_than: 3, extra: 'global' },
        { newer_than: 7, purl_type: 'maven' },
      ];

      expect(serializeAgeLimits({ denied, overrideRows: buildAgeOverrideRows(denied) })).toEqual([
        { newer_than: 3, extra: 'global' },
        { newer_than: 7, purl_type: 'npm', extra: 'retained' },
        { newer_than: 7, purl_type: 'maven' },
      ]);
    });

    it('removes a blank global limit after an ecosystem limit is added', () => {
      expect(
        serializeAgeLimits({
          denied: [{ newer_than: '' }],
          overrideRows: buildAgeOverrideRows([{ newer_than: 7, purl_type: 'npm' }]),
        }),
      ).toEqual([{ newer_than: 7, purl_type: 'npm' }]);
    });

    it('preserves a blank global limit while a row is awaiting selection', () => {
      expect(
        serializeAgeLimits({
          denied: [{ newer_than: '' }],
          overrideRows: [{ id: 'row-1', newer_than: 7, entries: [] }],
        }),
      ).toEqual([{ newer_than: '' }]);
    });

    it('allows an empty draft row but restores the default after the last row is removed', () => {
      expect(
        serializeAgeLimits({
          denied: [],
          overrideRows: [{ id: 'row-1', newer_than: 7, entries: [] }],
        }),
      ).toEqual([]);
      expect(serializeAgeLimits({ denied: [], overrideRows: [] })).toEqual([{ newer_than: 3 }]);
    });
  });
});
