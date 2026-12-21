import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { createAlert } from '~/alert';
import DiscussionActions from '~/wikis/wiki_notes/components/discussion_actions.vue';
import ResolveDiscussionButton from '~/notes/components/resolve_discussion_button.vue';
import createMockApollo from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import discussionToggleResolveMutation from '~/wikis/wiki_notes/graphql/discussion_toggle_resolve.mutation.graphql';

Vue.use(VueApollo);

jest.mock('~/alert');

describe('DiscussionActions', () => {
  let wrapper;
  let mockApollo;

  const createWrapper = (propsData = {}) => {
    mockApollo = createMockApollo();
    mockApollo.defaultClient.mutate = jest
      .fn()
      .mockResolvedValue({ data: { discussionToggleResolve: { errors: [] } } });

    wrapper = shallowMountExtended(DiscussionActions, {
      apolloProvider: mockApollo,
      propsData: {
        discussionId: '1',
        showResolveButton: true,
        ...propsData,
      },
    });
  };

  const findResolveDiscussionButton = () => wrapper.findComponent(ResolveDiscussionButton);

  describe('when showResolveButton is true', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('mounts without error', () => {
      expect(wrapper.exists()).toBe(true);
    });

    it('does show the resolve-discussion-button', () => {
      expect(findResolveDiscussionButton().exists()).toBe(true);
      expect(findResolveDiscussionButton().props('buttonTitle')).toBe('Resolve thread');
    });

    it('does set resolve-discussion-button to is-loading while the mutation is pending', async () => {
      // ensure the mutation does not resolve before the prop is tested
      mockApollo.defaultClient.mutate = jest.fn(() => new Promise(() => {}));

      await findResolveDiscussionButton().vm.$emit('on-click');
      await nextTick();

      expect(findResolveDiscussionButton().props('isResolving')).toBe(true);
    });

    describe('when the resolve discussion button is clicked', () => {
      beforeEach(async () => {
        findResolveDiscussionButton().vm.$emit('on-click');
        await waitForPromises();
      });

      it('sends a discussionToggleResolveMutation', () => {
        expect(mockApollo.defaultClient.mutate).toHaveBeenCalledWith({
          mutation: discussionToggleResolveMutation,
          variables: {
            id: '1',
            resolve: true,
          },
        });
        expect(createAlert).not.toHaveBeenCalled();
      });
    });

    describe('when the mutation is rejected', () => {
      beforeEach(async () => {
        mockApollo.defaultClient.mutate.mockRejectedValue(new Error('Network error'));
        findResolveDiscussionButton().vm.$emit('on-click');
        await waitForPromises();
      });

      it('shows an alert and resets loading', () => {
        expect(createAlert).toHaveBeenCalledWith({
          message: 'Something went wrong while resolving this discussion. Please try again.',
          error: expect.any(Error),
          captureError: true,
        });
        expect(findResolveDiscussionButton().props('isResolving')).toBe(false);
      });
    });

    describe('when the mutation payload contains errors', () => {
      beforeEach(async () => {
        mockApollo.defaultClient.mutate.mockResolvedValue({
          data: { discussionToggleResolve: { errors: ['Could not resolve discussion'] } },
        });
        findResolveDiscussionButton().vm.$emit('on-click');
        await waitForPromises();
      });

      it('shows an alert and resets loading', () => {
        expect(createAlert).toHaveBeenCalledWith({
          message: 'Something went wrong while resolving this discussion. Please try again.',
          error: expect.any(Error),
          captureError: true,
        });
        expect(findResolveDiscussionButton().props('isResolving')).toBe(false);
      });
    });
  });

  describe('when the discussion is resolved', () => {
    beforeEach(() => {
      createWrapper({ isResolved: true });
    });

    it('does show the resolve-discussion-button with the correct text', () => {
      expect(findResolveDiscussionButton().exists()).toBe(true);
      expect(findResolveDiscussionButton().props('buttonTitle')).toBe('Reopen thread');
    });

    describe('when the resolve discussion button is clicked', () => {
      beforeEach(async () => {
        findResolveDiscussionButton().vm.$emit('on-click');
        await waitForPromises();
      });

      it('sends a discussionToggleResolveMutation', () => {
        expect(mockApollo.defaultClient.mutate).toHaveBeenCalledWith({
          mutation: discussionToggleResolveMutation,
          variables: {
            id: '1',
            resolve: false,
          },
        });
        expect(createAlert).not.toHaveBeenCalled();
      });
    });

    describe('when the mutation is rejected', () => {
      beforeEach(async () => {
        mockApollo.defaultClient.mutate.mockRejectedValue(new Error('Network error'));
        findResolveDiscussionButton().vm.$emit('on-click');
        await waitForPromises();
      });

      it('shows a reopen alert and resets loading', () => {
        expect(createAlert).toHaveBeenCalledWith({
          message: 'Something went wrong while reopening this discussion. Please try again.',
          error: expect.any(Error),
          captureError: true,
        });
        expect(findResolveDiscussionButton().props('isResolving')).toBe(false);
      });
    });
  });

  describe('when showResolveButton is false', () => {
    beforeEach(() => {
      createWrapper({ showResolveButton: false });
    });

    it('mounts without error', () => {
      expect(wrapper.exists()).toBe(true);
    });

    it('does not show the resolve-discussion-button', () => {
      expect(findResolveDiscussionButton().exists()).toBe(false);
    });
  });
});
