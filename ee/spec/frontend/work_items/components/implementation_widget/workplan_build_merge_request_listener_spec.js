import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { ApolloClient } from '@apollo/client/core';
import { createMockSubscription } from 'mock-apollo-client';
import { shallowMount } from '@vue/test-utils';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import WorkplanBuildMergeRequestListener from 'ee/work_items/components/implementation_widget/workplan_build_merge_request_listener.vue';
import workItemBuildMergeRequestReviewersSubscription from 'ee/work_items/graphql/work_item_build_merge_request_reviewers.subscription.graphql';
import workItemBuildMergeRequestStateSubscription from 'ee/work_items/graphql/work_item_build_merge_request_state.subscription.graphql';

Vue.use(VueApollo);

describe('WorkplanBuildMergeRequestListener', () => {
  let wrapper;
  let reviewersSubscription;
  let stateSubscription;
  let reviewersHandler;
  let stateHandler;

  const mergeRequestId = 'gid://gitlab/MergeRequest/1';

  const createComponent = () => {
    reviewersHandler = jest.fn(() => {
      reviewersSubscription = createMockSubscription();
      return reviewersSubscription;
    });
    stateHandler = jest.fn(() => {
      stateSubscription = createMockSubscription();
      return stateSubscription;
    });

    wrapper = shallowMount(WorkplanBuildMergeRequestListener, {
      apolloProvider: createMockApollo([
        [workItemBuildMergeRequestReviewersSubscription, reviewersHandler],
        [workItemBuildMergeRequestStateSubscription, stateHandler],
      ]),
      propsData: { mergeRequestId },
    });
  };

  const emitState = async (state) => {
    stateSubscription.next({
      data: {
        mergeRequestMergeStatusUpdated: { __typename: 'MergeRequest', id: mergeRequestId, state },
      },
    });
    await waitForPromises();
  };

  const confirmSubscription = (subscription) => {
    const [{ context }] = ApolloClient.prototype.subscribe.mock.calls.findLast(
      ([{ query }]) => query === subscription,
    );
    context.onSubscriptionConfirmed();
  };

  beforeEach(() => {
    jest.spyOn(ApolloClient.prototype, 'subscribe');
    createComponent();
  });

  it('subscribes to the reviewers and the state of the merge request', () => {
    expect(reviewersHandler).toHaveBeenCalledWith({ issuableId: mergeRequestId });
    expect(stateHandler).toHaveBeenCalledWith({ issuableId: mergeRequestId });
  });

  it('does not emit updated before a subscription is confirmed', () => {
    expect(wrapper.emitted('updated')).toBeUndefined();
  });

  describe.each`
    name           | subscription
    ${'reviewers'} | ${workItemBuildMergeRequestReviewersSubscription}
    ${'state'}     | ${workItemBuildMergeRequestStateSubscription}
  `('when the $name subscription is confirmed or reconnects', ({ subscription }) => {
    beforeEach(() => {
      confirmSubscription(subscription);
    });

    it('emits updated', () => {
      expect(wrapper.emitted('updated')).toHaveLength(1);
    });
  });

  describe('when the reviewers change', () => {
    beforeEach(async () => {
      reviewersSubscription.next({
        data: {
          mergeRequestReviewersUpdated: { __typename: 'MergeRequest', id: mergeRequestId },
        },
      });
      await waitForPromises();
    });

    it('emits updated', () => {
      expect(wrapper.emitted('updated')).toHaveLength(1);
    });
  });

  describe.each(['merged', 'closed'])('when the merge request is %s', (state) => {
    beforeEach(async () => {
      await emitState(state);
    });

    it('emits updated', () => {
      expect(wrapper.emitted('updated')).toHaveLength(1);
    });
  });

  describe.each(['opened', 'locked'])('when the merge request is still %s', (state) => {
    beforeEach(async () => {
      await emitState(state);
    });

    it('does not emit updated', () => {
      expect(wrapper.emitted('updated')).toBeUndefined();
    });
  });
});
