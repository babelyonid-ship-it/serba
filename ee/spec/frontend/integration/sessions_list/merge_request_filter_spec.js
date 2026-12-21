import { lastRequestVariables, snapshotRequests } from 'ee_jest/integration/core/operation_helpers';
import {
  chooseFilteredSearchSuggestion,
  findFilteredSearchSuggestion,
  getText,
  requestVariablesSince,
  screen,
  setInputValue,
  waitAndClick,
  waitForApolloRequestsToSettle,
  waitForElement,
  waitForElementToBeNull,
} from 'ee_jest/integration/helpers/test_helpers';
import { findSessionTitles, mountSessionsListPage, waitForSessionTitles } from './test_setup';

const ALL_SESSIONS = ['Fix the failing pipeline', 'Review the README merge request'];
const LINKED_SESSIONS = ['Review the README merge request'];

const findScopeHint = () => screen.queryByTestId('scope-hint');
const findTermInput = () => screen.queryByTestId('filtered-search-term-input');
const findTokenInput = () => screen.queryByTestId('filtered-search-token-segment-input');
const findToken = () => screen.queryByTestId('filtered-search-token');
const findAlert = () => document.querySelector('.flash-container .gl-alert');

const openFilterSuggestions = async () => {
  const termInput = await waitForElement(findTermInput);
  termInput.focus();
  termInput.click();
};

const openMergeRequestToken = async () => {
  await openFilterSuggestions();
  await chooseFilteredSearchSuggestion('Merge request');
  await waitForElement(findToken);
};

const filterByMergeRequest = async (value) => {
  await openMergeRequestToken();
  setInputValue(await waitForElement(findTokenInput), value);
  await waitAndClick(() => screen.queryByTestId('search-button'));
};

describe('Sessions list merge request filter', () => {
  setupBeforeEach(async () => {
    mountSessionsListPage();
    await waitForSessionTitles(ALL_SESSIONS);
  });

  describe('with no merge request filter', () => {
    it('lists every session in the project', () => {
      expect(findSessionTitles()).toEqual(ALL_SESSIONS);
    });

    it('does not send a merge request IID', () => {
      expect(lastRequestVariables('getAgentFlows')).not.toHaveProperty('mergeRequestIid');
    });
  });

  describe('when choosing a merge request from the list', () => {
    beforeEach(async () => {
      await openMergeRequestToken();
      await chooseFilteredSearchSuggestion('!7 Add a README');
      await waitAndClick(() => screen.queryByTestId('search-button'));
      await waitForSessionTitles(LINKED_SESSIONS);
    });

    it('lists only the sessions linked to that merge request', () => {
      expect(findSessionTitles()).toEqual(LINKED_SESSIONS);
    });

    it('sends the merge request IID', () => {
      expect(lastRequestVariables('getAgentFlows').mergeRequestIid).toBe('7');
    });

    it('shows the merge request title in the token', () => {
      expect(getText(findToken())).toContain('Add a README');
    });
  });

  describe.each(['!', '#'])('when filtering by a merge request reference with "%s"', (prefix) => {
    beforeEach(async () => {
      await filterByMergeRequest(`${prefix}7`);
      await waitForSessionTitles(LINKED_SESSIONS);
    });

    it('lists only the sessions linked to that merge request', () => {
      expect(findSessionTitles()).toEqual(LINKED_SESSIONS);
    });

    it('sends the merge request IID without the prefix', () => {
      expect(lastRequestVariables('getAgentFlows').mergeRequestIid).toBe('7');
    });
  });

  describe('when filtering by a merge request that does not exist', () => {
    const findLoadingContainer = () => screen.queryByTestId('loading-container');

    beforeEach(async () => {
      await filterByMergeRequest('!8');
      await waitForElement(findScopeHint);
      await waitForElementToBeNull(findLoadingContainer);
    });

    it('says the merge request cannot be found', () => {
      expect(getText(findScopeHint())).toBe("Merge request !8 can't be found in this project.");
    });

    it('lists no sessions', () => {
      expect(findSessionTitles()).toEqual([]);
    });
  });

  describe('when filtering by a value that is not a merge request IID', () => {
    let baselineRequests;

    beforeEach(async () => {
      baselineRequests = snapshotRequests();
      await filterByMergeRequest('abc');
      await waitForElement(findScopeHint);
      await waitForApolloRequestsToSettle();
    });

    it('asks for a number', () => {
      expect(getText(findScopeHint())).toBe('Enter a number for a merge request, like 123.');
    });

    it('lists no sessions', () => {
      expect(findSessionTitles()).toEqual([]);
    });

    it('keeps the value in the token', () => {
      expect(getText(findToken())).toContain('abc');
    });

    it('does not send a merge request IID', () => {
      expect(requestVariablesSince(baselineRequests, 'getAgentFlows')).not.toContainEqual(
        expect.objectContaining({ mergeRequestIid: expect.anything() }),
      );
    });

    it('does not show an error alert', () => {
      expect(findAlert()).toBeNull();
    });
  });
});

describe('Sessions list without the merge request filter flag', () => {
  setupBeforeEach(async () => {
    mountSessionsListPage({ features: { sessionsMergeRequestFilter: false } });
    await waitForSessionTitles(ALL_SESSIONS);
  });

  beforeEach(async () => {
    await openFilterSuggestions();
    await waitForElement(() => findFilteredSearchSuggestion('Status'));
  });

  it('does not offer the merge request filter', () => {
    expect(findFilteredSearchSuggestion('Merge request')).toBeNull();
  });
});
