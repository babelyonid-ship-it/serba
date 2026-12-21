import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlCollapsibleListbox } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import createMockApollo from 'helpers/mock_apollo_helper';
import getProjectBranches from 'ee/ci/secrets/graphql/queries/get_project_branches.query.graphql';
import SecretBranchesField from 'ee/ci/secrets/components/secret_form/secret_branches_field.vue';
import { ALL_BRANCHES_OPTION, ALL_BRANCHES_TOGGLE_TEXT } from 'ee/ci/secrets/constants';
import { mockProjectBranches } from '../../mock_data';

jest.mock('~/alert');
Vue.use(VueApollo);

describe('SecretFormWrapper component', () => {
  let wrapper;
  let mockApollo;
  let mockProjectBranchesResponse;

  const { branchNames } = mockProjectBranches.data.project.repository;

  const defaultProps = {
    fullPath: 'full/path/to/entity',
    selectedBranch: '',
  };

  const findDropdown = () => wrapper.findComponent(GlCollapsibleListbox);
  const findCreateWildcardButton = () => wrapper.findComponentByTestId('create-wildcard-button');
  const findSearchQueryNote = () => wrapper.findByTestId('search-query-note');
  const findFooterDivider = () => wrapper.findByTestId('footer-divider');

  const createComponent = async ({
    isLoading = false,
    mountFn = shallowMountExtended,
    props = {},
    stubs = {},
  } = {}) => {
    const handlers = [[getProjectBranches, mockProjectBranchesResponse]];

    mockApollo = createMockApollo(handlers);

    wrapper = mountFn(SecretBranchesField, {
      apolloProvider: mockApollo,
      propsData: {
        ...defaultProps,
        ...props,
      },
      stubs,
    });

    if (!isLoading) {
      await waitForPromises();
    }
  };

  beforeEach(() => {
    mockProjectBranchesResponse = jest.fn().mockResolvedValue(mockProjectBranches);
  });

  describe('template', () => {
    beforeEach(() => {
      createComponent({ props: { state: true } });
    });

    it('passes state prop to listbox component', () => {
      expect(findDropdown().props('state')).toBe(true);
    });
  });

  describe('while query is loading', () => {
    it('shows loading icon', () => {
      createComponent({ isLoading: true });

      expect(findDropdown().props('loading')).toBe(true);
    });

    it('does not render the footer divider', () => {
      createComponent({ isLoading: true });

      expect(findFooterDivider().classes('gl-border-t-1')).toBe(false);
    });
  });

  describe('when query is successful', () => {
    beforeEach(async () => {
      await createComponent();
    });

    it('does not show loading icon', () => {
      expect(findDropdown().props('loading')).toBe(false);
    });

    it('renders the footer divider', () => {
      expect(findFooterDivider().classes('gl-border-t-1')).toBe(true);
    });

    it('renders search query note', () => {
      expect(findSearchQueryNote().text()).toBe(
        'Enter a search query to find more branches, or use * to create a wildcard.',
      );
    });

    it('loads fetched branch names as dropdown items with wildcard first', () => {
      expect(findDropdown().props('items')).toStrictEqual([
        ALL_BRANCHES_OPTION,
        { text: 'dev', value: 'dev' },
        { text: 'main', value: 'main' },
        { text: 'production', value: 'production' },
        { text: 'staging', value: 'staging' },
      ]);
    });
  });

  describe('when query is unsuccessful', () => {
    const error = new Error('Network error');

    beforeEach(async () => {
      mockProjectBranchesResponse = jest.fn().mockRejectedValue(error);
      await createComponent();
    });

    it('renders alert', () => {
      expect(createAlert).toHaveBeenCalledWith({
        message: 'An error occurred while fetching branches.',
        captureError: true,
        error,
      });
    });
  });

  describe('when selecting a branch', () => {
    beforeEach(async () => {
      await createComponent();
    });

    describe('when a branch is clicked', () => {
      beforeEach(() => {
        findDropdown().vm.$emit('select', 'main');
      });

      it('emits `select-branch`', () => {
        expect(wrapper.emitted('select-branch')).toEqual([['main']]);
      });
    });
  });

  describe('All branches option behavior', () => {
    beforeEach(async () => {
      await createComponent();
    });

    it('hides wildcard option during search', async () => {
      findDropdown().vm.$emit('search', 'main');
      await nextTick();

      const items = findDropdown().props('items');
      expect(items.find((i) => i.value === '*')).toBeUndefined();
    });

    describe('when wildcard option is selected', () => {
      beforeEach(() => {
        findDropdown().vm.$emit('select', '*');
      });

      it('emits select-branch with *', () => {
        expect(wrapper.emitted('select-branch')).toEqual([['*']]);
      });
    });

    describe('when wildcard is selected', () => {
      beforeEach(async () => {
        await createComponent({ props: { selectedBranch: '*' } });
      });

      it('displays "All (default)" as toggle text', () => {
        expect(findDropdown().props('toggleText')).toBe(ALL_BRANCHES_TOGGLE_TEXT);
      });
    });

    describe('when * is the selected branch', () => {
      beforeEach(async () => {
        await createComponent({ props: { selectedBranch: '*' } });
      });

      it('does not duplicate wildcard in list', () => {
        const wildcardItems = findDropdown()
          .props('items')
          .filter((i) => i.value === '*');
        expect(wildcardItems).toHaveLength(1);
      });
    });
  });

  describe('when search results are empty', () => {
    describe('with wildcard character', () => {
      beforeEach(async () => {
        createComponent();

        findDropdown().vm.$emit('search', 'stable/*');
        await nextTick();
      });

      it('renders create wildcard button if branch list does not contain search term', () => {
        expect(findCreateWildcardButton().exists()).toBe(true);
        expect(findCreateWildcardButton().text()).toBe('Create wildcard: stable/*');
      });

      describe('when button is clicked', () => {
        beforeEach(() => {
          findCreateWildcardButton().vm.$emit('click', 'stable/*');
        });

        it('sets new wildcard branch as the selected branch', () => {
          expect(wrapper.emitted('select-branch')).toStrictEqual([['stable/*']]);
        });
      });
    });

    describe('without wildcard character', () => {
      beforeEach(async () => {
        createComponent();

        findDropdown().vm.$emit('search', 'stable/');
        await nextTick();
      });

      it('does not render create wildcard button', () => {
        expect(findCreateWildcardButton().exists()).toBe(false);
      });
    });
  });

  describe('rendering wildcard as selected branch', () => {
    beforeEach(async () => {
      createComponent({ props: { selectedBranch: 'stable' } });

      findDropdown().vm.$emit('search', 'stable');
      await nextTick();
    });

    it('includes new branch in search if it matches search term', async () => {
      findDropdown().vm.$emit('search', 'stable');
      await nextTick();

      expect(findDropdown().props('items')).toHaveLength(branchNames.length + 1);
      expect(findDropdown().props('items')[0].text).toBe('stable');
    });

    it('excludes new branch in search if it does not match the search term', async () => {
      findDropdown().vm.$emit('search', 'different-branch');
      await nextTick();

      expect(findDropdown().props('items')).toHaveLength(branchNames.length);
    });
  });
});
