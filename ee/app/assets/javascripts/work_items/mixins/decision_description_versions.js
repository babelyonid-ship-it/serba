import * as Sentry from '~/sentry/sentry_browser_wrapper';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import { decisionLogQueryOptions } from '../utils/decision_log';

/**
 * The description versions that answering a Duo question saved, read from the decision log.
 * The notes list keeps their system notes apart, so each decision shows its own change.
 */
export default {
  mixins: [glFeatureFlagsMixin()],
  data() {
    return {
      decisionDescriptionVersionIds: [],
    };
  },
  apollo: {
    decisionDescriptionVersionIds: {
      ...decisionLogQueryOptions(),
      variables() {
        return { fullPath: this.fullPath, iid: this.workItemIid };
      },
      // Gated on the flag only. On the work item page the decision log widget has usually cached
      // this query already; for types without the widget it returns no decisions.
      skip() {
        return !this.workItemIid || !this.glFeatures?.decisionLog;
      },
      update(data) {
        return (data?.namespace?.workItem?.features?.decisionLog?.decisions?.nodes ?? [])
          .map((decision) => decision.descriptionVersion?.id)
          .filter(Boolean);
      },
      error(error) {
        Sentry.captureException(error);
      },
    },
  },
};
