import { groupSastFindingsByLine } from 'ee/diffs/components/inline_findings_utils';
import { sastData } from './mocks/inline_findings';

describe('EE Diffs Module Getters', () => {
  describe('groupSastFindingsByLine', () => {
    it("groups a file's SAST findings by their start line", () => {
      const grouped = groupSastFindingsByLine('index.js', sastData);

      expect(Object.keys(grouped)).toEqual(['1', '3']);
      expect(grouped[1][0]).toMatchObject({ line: 1, severity: 'low' });
      expect(grouped[3][0]).toMatchObject({ line: 3, severity: 'medium' });
    });

    describe('when the file has no findings', () => {
      it('returns an empty object', () => {
        expect(groupSastFindingsByLine('does-not-exist.js', sastData)).toEqual({});
      });
    });

    describe('when there is no report', () => {
      it('returns an empty object', () => {
        expect(groupSastFindingsByLine('index.js', null)).toEqual({});
      });
    });
  });

  const codeFlowDetails = [
    {
      name: 'code_flows',
      items: [],
    },
  ];

  it.each`
    line | details
    ${1} | ${codeFlowDetails}
    ${2} | ${'no'}
  `('finds details on line $line', ({ line, details }) => {
    const [finding] = groupSastFindingsByLine('index.js', sastData)[line] ?? [];

    if (details === 'no') {
      expect(finding).toBeUndefined();
    } else {
      expect(finding).toMatchObject({ line, details });
    }
  });
});
