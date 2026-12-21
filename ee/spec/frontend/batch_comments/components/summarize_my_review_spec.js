import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { v4 as uuidv4 } from 'uuid';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import createMockApollo from 'helpers/mock_apollo_helper';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import SummarizeMyReview from 'ee/batch_comments/components/summarize_my_review.vue';
import aiResponseSubscription from 'ee/graphql_shared/subscriptions/ai_completion_response.subscription.graphql';
import summarizeReviewMutation from 'ee/batch_comments/graphql/summarize_review.mutation.graphql';
import { GENIE_CHAT_MODEL_ROLES } from 'ee/ai/constants';

jest.mock('~/alert');
jest.mock('uuid');

Vue.use(VueApollo);

let wrapper;
let subscriptionHandlerMock;
let mutationHandlerMock;

function createComponent(summarizeReviewLoading = true) {
  const apolloProvider = createMockApollo([
    [aiResponseSubscription, subscriptionHandlerMock],
    [summarizeReviewMutation, mutationHandlerMock],
  ]);

  wrapper = mountExtended(SummarizeMyReview, {
    propsData: {
      id: 1,
      summarizeReviewLoading,
    },
    apolloProvider,
  });
}

const subscriptionResponsePartial = {
  id: '123',
  requestId: '123',
  role: GENIE_CHAT_MODEL_ROLES.assistant,
  timestamp: '2021-05-26T14:00:00.000Z',
  content: null,
  contentHtml: null,
  extras: null,
  type: null,
  chunkId: null,
  threadId: null,
};

const findButton = () => wrapper.findByTestId('mutation-trigger');

describe('Summarize review', () => {
  beforeEach(() => {
    window.gon.current_user_id = 1;
    uuidv4.mockImplementation(() => 'uuid');
    mutationHandlerMock = jest
      .fn()
      .mockResolvedValue({ data: { aiAction: { errors: [], __typename: 'AiActionPayload' } } });
    subscriptionHandlerMock = jest.fn().mockResolvedValue({
      data: {
        aiCompletionResponse: {
          ...subscriptionResponsePartial,
          content: 'This is a summary',
          errors: [],
        },
      },
    });
  });

  afterEach(() => {
    mutationHandlerMock.mockRestore();
    subscriptionHandlerMock.mockRestore();
  });

  it('calls mutation button is clicked', async () => {
    createComponent(false);

    findButton().trigger('click');

    await nextTick();

    expect(wrapper.emitted('loading')).toEqual([[true]]);
    expect(mutationHandlerMock).toHaveBeenCalledWith({
      resourceId: 'gid://gitlab/MergeRequest/1',
      clientSubscriptionId: 'uuid',
    });
  });

  describe('when subscription returns value', () => {
    beforeEach(async () => {
      createComponent();
      findButton().trigger('click');
      await nextTick();
      await waitForPromises();
    });

    it('emits input event', () => {
      expect(wrapper.emitted('loading')).toEqual([[false]]);
      expect(wrapper.emitted('input')).toEqual([['This is a summary']]);
    });
  });

  describe('when subscription returns an error', () => {
    beforeEach(async () => {
      subscriptionHandlerMock = jest.fn().mockResolvedValue({
        data: {
          aiCompletionResponse: {
            ...subscriptionResponsePartial,
            errors: ['Error'],
          },
        },
      });
      createComponent();
      findButton().trigger('click');
      await nextTick();
      await waitForPromises();
    });

    it('calls createAlert', () => {
      expect(subscriptionHandlerMock).toHaveBeenCalledWith({
        userId: 'gid://gitlab/User/1',
        resourceId: 'gid://gitlab/MergeRequest/1',
        clientSubscriptionId: 'uuid',
        htmlResponse: true,
      });
      expect(createAlert).toHaveBeenCalledWith({ message: 'Error' });
      expect(wrapper.emitted('loading')).toEqual([[false]]);
    });
  });

  describe('when the mutation fails', () => {
    beforeEach(async () => {
      mutationHandlerMock = jest.fn().mockRejectedValue(new Error('Network error'));
      createComponent(false);
      findButton().trigger('click');
      await waitForPromises();
    });

    it('alerts and stops loading', () => {
      expect(createAlert).toHaveBeenCalledWith(
        expect.objectContaining({
          message: 'There was an error summarizing your pending comments.',
        }),
      );
      expect(wrapper.emitted('loading')).toEqual([[true], [false]]);
    });
  });
});
