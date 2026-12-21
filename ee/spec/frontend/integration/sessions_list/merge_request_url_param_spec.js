import { lastRequestVariables } from 'ee_jest/integration/core/operation_helpers';
import { getText, screen, waitForAssertion } from 'ee_jest/integration/helpers/test_helpers';
import { mountSessionsListPage, waitForSessionTitles } from './test_setup';

const findToken = () => screen.queryByTestId('filtered-search-token');

describe('Sessions list merge request URL param', () => {
  describe('with merge_request_iid=!7 in the URL', () => {
    setupBeforeEach(async () => {
      mountSessionsListPage({ search: '?merge_request_iid=!7' });
      await waitForSessionTitles(['Review the README merge request']);
      await waitForAssertion(() => {
        expect(getText(findToken())).toContain('Add a README');
      });
    });

    it('filters by the merge request from the URL', () => {
      expect(lastRequestVariables('getAgentFlows').mergeRequestIid).toBe('7');
    });

    it('shows the merge request as an applied filter', () => {
      expect(getText(findToken())).toContain('Add a README');
    });
  });
});
