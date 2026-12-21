import * as tableUtils from '~/lib/utils/table_utility';

describe('table_utility', () => {
  describe('sortObjectToString', () => {
    it('returns a sorting string ending in "DESC" for a descending sort', () => {
      expect(tableUtils.sortObjectToString({ sortBy: 'mergedAt', sortDesc: true })).toBe(
        'MERGED_AT_DESC',
      );
    });

    it('returns a sorting string ending in "ASC" for an ascending sort', () => {
      expect(tableUtils.sortObjectToString({ sortBy: 'mergedAt', sortDesc: false })).toBe(
        'MERGED_AT_ASC',
      );
    });
  });

  describe('sortStringToObject', () => {
    it.each`
      sortBy        | sortDesc | sortString
      ${'mergedAt'} | ${true}  | ${'MERGED_AT_DESC'}
      ${'mergedAt'} | ${false} | ${'MERGED_AT_ASC'}
      ${'severity'} | ${true}  | ${'SEVERITY_DESC'}
      ${'severity'} | ${false} | ${'SEVERITY_ASC'}
      ${null}       | ${null}  | ${'SEVERITY'}
      ${null}       | ${null}  | ${''}
    `(
      'returns the expected sort object for the sort string "$sortString"',
      ({ sortBy, sortDesc, sortString }) => {
        expect(tableUtils.sortStringToObject(sortString)).toStrictEqual({ sortBy, sortDesc });
      },
    );
  });
});
