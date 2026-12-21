import { GlLoadingIcon } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import getDiffWithCommit from 'test_fixtures/merge_request_diffs/with_commit.json';
import ReviewTabContainer from '~/add_context_commits_modal/components/review_tab_container.vue';
import CommitItem from '~/diffs/components/commit_item.vue';

describe('ReviewTabContainer', () => {
  let wrapper;
  const { commit } = getDiffWithCommit;

  const createWrapper = (props = {}) => {
    wrapper = shallowMount(ReviewTabContainer, {
      propsData: {
        tab: 'commits',
        isLoading: false,
        loadingError: false,
        loadingFailedText: 'Failed to load commits',
        commits: [],
        selectedRow: [],
        ...props,
      },
    });
  };

  beforeEach(() => {
    createWrapper();
  });

  describe('when commits are being loaded', () => {
    beforeEach(() => {
      createWrapper({ isLoading: true });
    });

    it('shows loading icon', () => {
      expect(wrapper.findComponent(GlLoadingIcon).exists()).toBe(true);
    });
  });

  describe('when API call fails', () => {
    beforeEach(() => {
      createWrapper({ loadingError: true });
    });

    it('shows loading error text', () => {
      expect(wrapper.text()).toContain('Failed to load commits');
    });
  });

  describe('when commits are not present', () => {
    it('shows "No commits present here"', () => {
      expect(wrapper.text()).toContain('No commits present here');
    });
  });

  it('renders all passed commits as list', () => {
    createWrapper({ commits: [commit] });
    expect(wrapper.findAllComponents(CommitItem)).toHaveLength(1);
  });

  describe('when commit checkbox is changed', () => {
    beforeEach(() => {
      createWrapper({ commits: [commit] });
      const commitItem = wrapper.findComponent(CommitItem);
      commitItem.vm.$emit('handle-checkbox-change', true);
    });

    it('emits handle-commit-select event', () => {
      expect(wrapper.emitted('handle-commit-select')).toHaveLength(1);
      expect(wrapper.emitted('handle-commit-select')[0]).toEqual([[0, true]]);
    });
  });
});
