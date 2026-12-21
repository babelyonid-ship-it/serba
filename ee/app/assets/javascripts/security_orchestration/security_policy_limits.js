import { s__ } from '~/locale';
import securityPolicyLimitsQuery from './graphql/queries/security_policy_limits.query.graphql';
import { scheduleQueryRetry } from './graphql/query_retry';

export const POLICY_LIMITS_LOAD_ERROR = s__(
  "SecurityOrchestration|Couldn't load policy limits. GitLab still checks action and schedule limits when you save.",
);

/**
 * Loads `securityPolicyLimits` for the injected `namespacePath`.
 *
 * The limits fail open: until they settle, and after the retries fail, the editor applies
 * none. On save the backend still rejects policies over the action and schedule limits. `securityPolicyLimitsSettled` turns
 * true once they load or fail, and `securityPolicyLimitsFailed` once the retries fail.
 */
export const securityPolicyLimitsMixin = () => ({
  inject: ['namespacePath'],
  data() {
    return {
      securityPolicyLimits: null,
      securityPolicyLimitsSettled: false,
      securityPolicyLimitsFailed: false,
      securityPolicyLimitsRetryCount: 0,
    };
  },
  apollo: {
    securityPolicyLimits: {
      query: securityPolicyLimitsQuery,
      variables() {
        return { fullPath: this.namespacePath };
      },
      update(data) {
        return data.namespace?.securityPolicyLimits || null;
      },
      result({ data }) {
        if (!data) return;

        this.securityPolicyLimitsSettled = true;
        this.securityPolicyLimitsFailed = false;
      },
      error(error) {
        this.securityPolicyLimitsRetryTimeout = scheduleQueryRetry({
          error,
          retryCount: this.securityPolicyLimitsRetryCount,
          refetch: async () => {
            try {
              await this.$apollo.queries.securityPolicyLimits.refetch();
            } catch {
              // A failed refetch also reaches this hook, which decides whether to retry again.
            }
          },
        });

        if (this.securityPolicyLimitsRetryTimeout) {
          this.securityPolicyLimitsRetryCount += 1;
        } else {
          this.securityPolicyLimitsSettled = true;
          this.securityPolicyLimitsFailed = true;
        }
      },
    },
  },
  beforeUnmount() {
    clearTimeout(this.securityPolicyLimitsRetryTimeout);
  },
});
