import { groupingStrategyFor } from '~/work_items/board/grouping';

describe('groupingStrategyFor', () => {
  // 'status' resolves to a strategy in both editions (placeholder in CE, real
  // strategy in EE), so the only case actually worth testing here is the unsupported one.
  it.each(['assignee', 'constructor', 'toString', '__proto__'])(
    'returns null for the unsupported property %s',
    (property) => {
      expect(groupingStrategyFor(property)).toBe(null);
    },
  );
});
