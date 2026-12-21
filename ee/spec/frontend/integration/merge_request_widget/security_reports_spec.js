import { getText, waitForElement } from 'ee_jest/integration/helpers/test_helpers';
import { findSecuritySummary, mountMergeRequestWidget } from './test_setup';

const findLoadedSecuritySummary = () => {
  const summary = findSecuritySummary();

  return summary && !getText(summary).includes('is loading') ? summary : null;
};

describe('Merge request widget security reports', () => {
  describe.each`
    scenario                                                 | state                            | summary
    ${'when the target branch has no scans to compare with'} | ${'SECURITY_SOURCE_BRANCH_ONLY'} | ${'Security scanning detected 5 potential vulnerabilities for the source branch only 0 critical, 0 high, and 5 others'}
    ${'when the target branch has scans to compare with'}    | ${'SECURITY_NO_NEW_FINDINGS'}    | ${'Security scanning detected no new potential vulnerabilities'}
  `('$scenario', ({ state, summary }) => {
    setupBeforeEach(async () => {
      mountMergeRequestWidget(state);
      await waitForElement(findLoadedSecuritySummary);
    });

    it('shows the summary of the comparison', () => {
      expect(getText(findSecuritySummary())).toBe(summary);
    });
  });
});
