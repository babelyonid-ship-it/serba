export const SECRETS_CACHE_CONFIG = {
  typePolicies: {
    // Neither type has an ID, and the queries under the same root field select different fields of
    // them. Polled results are cached, so without merging each response would drop the others' fields.
    ProjectSecretsManager: { merge: true },
    CiVariablesSecretsMigration: { merge: true },
  },
};
