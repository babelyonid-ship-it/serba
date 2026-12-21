<script>
import { STATUS_CLOSED, STATUS_MERGED } from '~/issues/constants';
import { normalizeRender } from '~/lib/utils/vue3compat/normalize_render';
import workItemBuildMergeRequestReviewersSubscription from 'ee/work_items/graphql/work_item_build_merge_request_reviewers.subscription.graphql';
import workItemBuildMergeRequestStateSubscription from 'ee/work_items/graphql/work_item_build_merge_request_state.subscription.graphql';

const subscriptionOptions = {
  context() {
    return { onSubscriptionConfirmed: () => this.$emit('updated') };
  },
  variables() {
    return { issuableId: this.mergeRequestId };
  },
};

export default normalizeRender({
  name: 'WorkplanBuildMergeRequestListener',
  props: {
    mergeRequestId: {
      type: String,
      required: true,
    },
  },
  emits: ['updated'],
  apollo: {
    $subscribe: {
      reviewers: {
        ...subscriptionOptions,
        query: workItemBuildMergeRequestReviewersSubscription,
        result({ data }) {
          if (data?.mergeRequestReviewersUpdated) this.$emit('updated');
        },
      },
      state: {
        ...subscriptionOptions,
        query: workItemBuildMergeRequestStateSubscription,
        result({ data }) {
          const state = data?.mergeRequestMergeStatusUpdated?.state;

          if ([STATUS_MERGED, STATUS_CLOSED].includes(state)) this.$emit('updated');
        },
      },
    },
  },
  render() {
    return null;
  },
});
</script>
