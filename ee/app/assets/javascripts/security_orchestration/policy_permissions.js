import securityPolicyPermissionsQuery from './graphql/queries/security_policy_permissions.query.graphql';
import { scheduleQueryRetry } from './graphql/query_retry';
import { reportError } from './services';

export const PERMISSIONS_STATE = {
  LOADING: 'loading',
  ALLOWED: 'allowed',
  DENIED: 'denied',
  FAILED: 'failed',
};

/**
 * @param {Object} options
 * @param {Object|null} options.permissions the namespace `userPermissions`, `null` until loaded
 * @param {Boolean} options.failed whether the request failed after its retries
 * @returns {String} one of PERMISSIONS_STATE
 */
export const getPermissionsState = ({ permissions, failed }) => {
  if (permissions) {
    const { createSecurityPolicy, modifySecurityPolicy } = permissions;
    return createSecurityPolicy || modifySecurityPolicy
      ? PERMISSIONS_STATE.ALLOWED
      : PERMISSIONS_STATE.DENIED;
  }

  return failed ? PERMISSIONS_STATE.FAILED : PERMISSIONS_STATE.LOADING;
};

/**
 * Loads `securityPolicyPermissions` for the injected `namespacePath`, retrying network and 5xx
 * failures, and exposes `permissionsState`, `hasPermissionsError` and `disableScanPolicyUpdate`.
 */
export const policyPermissionsMixin = {
  apollo: {
    securityPolicyPermissions: {
      query: securityPolicyPermissionsQuery,
      variables() {
        return { fullPath: this.namespacePath };
      },
      update(data) {
        return data?.namespace?.userPermissions ?? {};
      },
      error(e) {
        this.handlePermissionsError(e);
      },
    },
  },
  data() {
    return {
      permissionsFailed: false,
      permissionsRetryCount: 0,
      securityPolicyPermissions: null,
    };
  },
  computed: {
    permissionsState() {
      return getPermissionsState({
        permissions: this.securityPolicyPermissions,
        failed: this.permissionsFailed,
      });
    },
    hasPermissionsError() {
      return this.permissionsState === PERMISSIONS_STATE.FAILED;
    },
    disableScanPolicyUpdate() {
      return this.permissionsState !== PERMISSIONS_STATE.ALLOWED;
    },
  },
  beforeUnmount() {
    clearTimeout(this.permissionsRetryTimeout);
  },
  methods: {
    handlePermissionsError(error) {
      this.permissionsRetryTimeout = scheduleQueryRetry({
        error,
        retryCount: this.permissionsRetryCount,
        refetch: this.refetchPermissions,
      });

      if (this.permissionsRetryTimeout === null) {
        reportError(error);
        this.permissionsFailed = true;
        return;
      }

      this.permissionsRetryCount += 1;
    },
    refetchPermissions() {
      // A failed refetch reaches the query's error hook, so the rejection needs no handling here.
      this.$apollo.queries.securityPolicyPermissions.refetch().catch(() => {});
    },
    retryPermissions() {
      this.permissionsFailed = false;
      this.permissionsRetryCount = 0;
      this.refetchPermissions();
    },
  },
};
