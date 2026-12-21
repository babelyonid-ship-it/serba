import { setCurrentUser } from 'helpers/current_user_helper';
import {
  getText,
  screen,
  waitForAssertion,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  mountListWithQuery,
  expectListToShow,
  useFilterSpec,
  useListFixture,
  expectListRequestParams,
  expectTokensToShow,
} from './filter_shared_test_helpers';
import { FILTER_VALUES, WORK_ITEMS } from './filter_test_constants';

const { ASSIGNABLE_USER: AUTHOR, SECOND_ASSIGNABLE_USER: SECOND_AUTHOR } = FILTER_VALUES;

const findTermInput = () => screen.queryByTestId('filtered-search-term-input');
const findTokenInput = () => screen.queryByTestId('filtered-search-token-segment-input');
const findSuggestionElements = () => [
  ...document.querySelectorAll('[data-testid="filtered-search-suggestion"]'),
];
const findSuggestions = () => findSuggestionElements().map((el) => getText(el));

// The search bar selects a suggestion on mousedown, so a plain click does nothing.
const pickSuggestion = async (text) => {
  const suggestion = await waitForElement(
    () => findSuggestionElements().find((el) => getText(el).includes(text)) ?? null,
  );

  suggestion.dispatchEvent(new MouseEvent('mousedown', { bubbles: true, cancelable: true }));
};

describe('Work items list - author filter', () => {
  useFilterSpec();

  it('filters to work items created by the author', async () => {
    useListFixture('WITH_AUTHOR');
    mountListWithQuery(`?author_username=${AUTHOR}`);

    await expectListToShow([WORK_ITEMS.LINKABLE]);

    expectListRequestParams({ author_username: 'assignable_user' });
  });

  it('filters out work items created by the author', async () => {
    useListFixture('WITHOUT_AUTHOR');
    mountListWithQuery(`?not[author_username][]=${AUTHOR}`);

    await expectListToShow([
      WORK_ITEMS.DEPENDENT,
      WORK_ITEMS.SECOND,
      WORK_ITEMS.CHILD_TASK,
      WORK_ITEMS.BLOCKING,
      WORK_ITEMS.AGENT_PLAN,
    ]);

    expectListRequestParams({ 'not[author_username][]': 'assignable_user' });
  });

  it('filters to work items created by one of several authors', async () => {
    useListFixture('WITH_ANY_OF_AUTHORS');
    mountListWithQuery(`?or[author_username][]=${AUTHOR}&or[author_username][]=${SECOND_AUTHOR}`);

    await expectListToShow([WORK_ITEMS.CHILD_TASK, WORK_ITEMS.LINKABLE]);

    expectListRequestParams({
      'or[author_usernames][]': ['assignable_user', 'second_assignable_user'],
    });
  });

  describe('when picking the author from the search bar', () => {
    beforeEach(async () => {
      setCurrentUser({
        id: window.gon.current_user_id,
        username: AUTHOR,
        name: 'Assignable User',
        avatarUrl: '',
      });
      useListFixture('OPENED');
      mountListWithQuery('');

      const input = await waitForElement(findTermInput);
      input.focus();
      input.click();
      await pickSuggestion('Author');
      await pickSuggestion('=');
    });

    it('offers the current user as a suggestion', async () => {
      await waitForAssertion(() =>
        expect(findSuggestions().join(' ')).toContain('Assignable User'),
      );
    });

    describe('when selecting the current user', () => {
      beforeEach(async () => {
        await pickSuggestion('Assignable User');
        await waitForElement(findTokenInput);
      });

      it('shows the author token', async () => {
        await expectTokensToShow(['State is Open', 'Author is assignable_user']);
      });
    });
  });
});
