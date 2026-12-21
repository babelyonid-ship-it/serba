import { GlFilteredSearchSuggestion } from '@gitlab/ui';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import BaseToken from '~/vue_shared/components/filtered_search_bar/tokens/base_token.vue';
import MergeRequestToken from 'ee/ai/duo_agents_platform/components/common/merge_request_token.vue';
import searchSessionsMergeRequests from 'ee/ai/duo_agents_platform/graphql/queries/search_sessions_merge_requests.query.graphql';

jest.mock('~/alert');

Vue.use(VueApollo);

describe('MergeRequestToken', () => {
  let wrapper;
  let searchHandler;

  const mergeRequests = [
    { id: 'gid://gitlab/MergeRequest/1', iid: '7', title: 'Add a README' },
    { id: 'gid://gitlab/MergeRequest/2', iid: '8', title: 'Fix the pipeline' },
  ];
  const config = {
    type: 'flow-merge-request',
    title: 'Merge request',
    fullPath: 'group/project',
  };

  const searchResponse = (nodes) => ({
    data: { project: { id: 'gid://gitlab/Project/1', mergeRequests: { nodes } } },
  });

  const BaseTokenStub = stubComponent(BaseToken, {
    template: `
      <div>
        <span data-testid="view">
          <slot
            name="view"
            :view-token-props="{
              inputValue: value.data,
              activeTokenValue: getActiveTokenValue(suggestions, value.data),
            }"
          />
        </span>
        <slot name="suggestions-list" :suggestions="suggestions" />
        <slot name="footer" />
      </div>
    `,
  });

  const createWrapper = ({ value = { data: '', operator: '=' }, tokenConfig = config } = {}) => {
    wrapper = shallowMountExtended(MergeRequestToken, {
      apolloProvider: createMockApollo([[searchSessionsMergeRequests, searchHandler]]),
      propsData: { config: tokenConfig, value, active: true },
      stubs: {
        BaseToken: BaseTokenStub,
        GlFilteredSearchSuggestion: stubComponent(GlFilteredSearchSuggestion, {
          template: '<div data-testid="suggestion" :data-value="value"><slot /></div>',
        }),
      },
    });
  };

  const findBaseToken = () => wrapper.findComponent(BaseToken);
  const findRequiresProject = () => wrapper.findByTestId('merge-request-requires-project');
  const findView = () => wrapper.findByTestId('view');
  const findSuggestions = () =>
    wrapper.findAllByTestId('suggestion').wrappers.map((suggestion) => ({
      value: suggestion.attributes('data-value'),
      text: suggestion.text().replace(/\s+/g, ' '),
    }));
  const fetchSuggestions = (search) => {
    findBaseToken().vm.$emit('fetch-suggestions', search);
    return waitForPromises();
  };

  beforeEach(() => {
    searchHandler = jest.fn().mockResolvedValue(searchResponse(mergeRequests));
  });

  describe('when mounted', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('passes the config and value to the base token', () => {
      expect(findBaseToken().props()).toMatchObject({
        config,
        value: { data: '', operator: '=' },
        active: true,
        suggestions: [],
        suggestionsLoading: false,
      });
    });

    it('does not search yet', () => {
      expect(searchHandler).not.toHaveBeenCalled();
    });
  });

  describe('when fetching suggestions without a search term', () => {
    beforeEach(async () => {
      createWrapper();
      await fetchSuggestions('');
    });

    it('lists recently updated merge requests', () => {
      expect(searchHandler).toHaveBeenCalledWith({ projectPath: 'group/project' });
    });

    it('does not explain the project requirement', () => {
      expect(findRequiresProject().exists()).toBe(false);
    });

    it('renders each merge request as a suggestion', () => {
      expect(findSuggestions()).toEqual([
        { value: '7', text: '!7 Add a README' },
        { value: '8', text: '!8 Fix the pipeline' },
      ]);
    });
  });

  describe('while suggestions are loading', () => {
    beforeEach(async () => {
      searchHandler.mockReturnValue(new Promise(() => {}));
      createWrapper();
      findBaseToken().vm.$emit('fetch-suggestions', '');
      await waitForPromises();
    });

    it('shows the loading state', () => {
      expect(findBaseToken().props('suggestionsLoading')).toBe(true);
    });
  });

  describe.each(['42', '!42', '#42', ' !42 '])('when fetching suggestions for "%s"', (search) => {
    beforeEach(async () => {
      createWrapper();
      await fetchSuggestions(search);
    });

    it('looks up the merge request by IID', () => {
      expect(searchHandler).toHaveBeenCalledWith({ projectPath: 'group/project', iids: ['42'] });
    });
  });

  describe('when fetching suggestions for a title', () => {
    beforeEach(async () => {
      createWrapper();
      await fetchSuggestions(' README ');
    });

    it('searches merge request titles', () => {
      expect(searchHandler).toHaveBeenCalledWith({
        projectPath: 'group/project',
        search: 'README',
        in: ['TITLE'],
      });
    });
  });

  describe('when no project path is set', () => {
    beforeEach(async () => {
      createWrapper({ tokenConfig: { ...config, fullPath: '' } });
      await fetchSuggestions('');
    });

    it('does not search', () => {
      expect(searchHandler).not.toHaveBeenCalled();
    });

    it('explains why a project is needed', () => {
      expect(findRequiresProject().text()).toBe('Select a project to filter by merge request.');
    });
  });

  describe('when the project path changes', () => {
    const otherMergeRequests = [
      { id: 'gid://gitlab/MergeRequest/3', iid: '7', title: 'Other project README' },
    ];

    beforeEach(async () => {
      createWrapper({ value: { data: '7', operator: '=' } });
      await fetchSuggestions('7');
      searchHandler.mockResolvedValue(searchResponse(otherMergeRequests));
      await wrapper.setProps({ config: { ...config, fullPath: 'group/other' } });
      await waitForPromises();
    });

    it('searches the new project for the current value', () => {
      expect(searchHandler).toHaveBeenLastCalledWith({ projectPath: 'group/other', iids: ['7'] });
    });

    it('shows the merge request from the new project', () => {
      expect(findView().text()).toBe('Other project README');
    });
  });

  describe('when the project path is removed', () => {
    beforeEach(async () => {
      createWrapper();
      await fetchSuggestions('');
      await wrapper.setProps({ config: { ...config, fullPath: '' } });
    });

    it('clears the previous project suggestions', () => {
      expect(findSuggestions()).toEqual([]);
    });
  });

  describe('when the previous project responds after the project path changes', () => {
    beforeEach(async () => {
      let resolvePreviousSearch;
      searchHandler
        .mockReturnValueOnce(
          new Promise((resolve) => {
            resolvePreviousSearch = resolve;
          }),
        )
        .mockResolvedValueOnce(
          searchResponse([
            { id: 'gid://gitlab/MergeRequest/3', iid: '9', title: 'Other project README' },
          ]),
        );
      createWrapper();
      findBaseToken().vm.$emit('fetch-suggestions', '');
      await wrapper.setProps({ config: { ...config, fullPath: 'group/other' } });
      await waitForPromises();
      resolvePreviousSearch(searchResponse(mergeRequests));
      await waitForPromises();
    });

    it('keeps the new project suggestions', () => {
      expect(findSuggestions()).toEqual([{ value: '9', text: '!9 Other project README' }]);
    });
  });

  describe('when the previous project responds while the new project is loading', () => {
    beforeEach(async () => {
      let resolvePreviousSearch;
      searchHandler
        .mockReturnValueOnce(
          new Promise((resolve) => {
            resolvePreviousSearch = resolve;
          }),
        )
        .mockReturnValueOnce(new Promise(() => {}));
      createWrapper();
      findBaseToken().vm.$emit('fetch-suggestions', '');
      await wrapper.setProps({ config: { ...config, fullPath: 'group/other' } });
      resolvePreviousSearch(searchResponse(mergeRequests));
      await waitForPromises();
    });

    it('keeps loading', () => {
      expect(findBaseToken().props('suggestionsLoading')).toBe(true);
    });
  });

  describe('when the previous project search fails after the project path changes', () => {
    beforeEach(async () => {
      let rejectPreviousSearch;
      searchHandler.mockReturnValueOnce(
        new Promise((resolve, reject) => {
          rejectPreviousSearch = reject;
        }),
      );
      createWrapper();
      findBaseToken().vm.$emit('fetch-suggestions', '');
      await wrapper.setProps({ config: { ...config, fullPath: 'group/other' } });
      await waitForPromises();
      rejectPreviousSearch(new Error('Network error'));
      await waitForPromises();
    });

    it('does not show an alert', () => {
      expect(createAlert).not.toHaveBeenCalled();
    });
  });

  describe('when the project path is removed during a search', () => {
    beforeEach(async () => {
      let resolvePreviousSearch;
      searchHandler.mockReturnValueOnce(
        new Promise((resolve) => {
          resolvePreviousSearch = resolve;
        }),
      );
      createWrapper();
      findBaseToken().vm.$emit('fetch-suggestions', '');
      await wrapper.setProps({ config: { ...config, fullPath: '' } });
      resolvePreviousSearch(searchResponse(mergeRequests));
      await waitForPromises();
    });

    it('stops loading', () => {
      expect(findBaseToken().props('suggestionsLoading')).toBe(false);
    });

    it('shows no suggestions', () => {
      expect(findSuggestions()).toEqual([]);
    });
  });

  describe('when fetching suggestions fails', () => {
    beforeEach(async () => {
      searchHandler.mockRejectedValue(new Error('Network error'));
      createWrapper();
      await fetchSuggestions('');
    });

    it('shows an alert', () => {
      expect(createAlert).toHaveBeenCalledWith({
        message: 'There was a problem fetching merge requests.',
        captureError: true,
        error: expect.any(Error),
      });
    });

    it('stops loading', () => {
      expect(findBaseToken().props('suggestionsLoading')).toBe(false);
    });
  });

  describe.each(['7', '!7', '#7'])('when the value "%s" matches a suggestion', (data) => {
    beforeEach(async () => {
      createWrapper({ value: { data, operator: '=' } });
      await fetchSuggestions(data);
    });

    it('shows the merge request title', () => {
      expect(findView().text()).toBe('Add a README');
    });
  });

  describe.each(['99', 'abc'])('when the value "%s" matches no suggestion', (data) => {
    beforeEach(async () => {
      createWrapper({ value: { data, operator: '=' } });
      await fetchSuggestions('');
    });

    it('shows the value as typed', () => {
      expect(findView().text()).toBe(data);
    });
  });
});
