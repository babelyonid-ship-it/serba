export const creditCapsCacheConfig = {
  typePolicies: {
    Query: {
      fields: {
        // Keep existing subscriptionUsage data when an incoming write resolves
        // it to null (e.g. a writeQuery that only touches a subset of fields).
        subscriptionUsage: {
          merge(existing, incoming, { mergeObjects }) {
            if (incoming == null) return existing ?? incoming;

            return mergeObjects(existing, incoming);
          },
        },
      },
    },
    // getCreditCaps, getSpendProfiles, and getUserOverrides each select a
    // disjoint subset of fields on this un-normalized type. merge: true makes
    // Apollo accumulate writes rather than replace the whole object each time.
    GitlabSubscriptionBudgetCaps: {
      merge: true,
    },
  },
};
