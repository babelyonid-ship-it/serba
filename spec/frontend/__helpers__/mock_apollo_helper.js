import { createMockApolloHelpers } from '@gitlab/frontend-tests/unit/apollo';
import VueApollo from 'vue-apollo';
import possibleTypes from '~/graphql_shared/possible_types.json';
import { typePolicies } from '~/lib/graphql';

const helpers = createMockApolloHelpers({
  cacheOptions: { possibleTypes, typePolicies },
  VueApollo,
});

export const { createMockClient, createControlledMockApollo } = helpers;
export default helpers.createMockApollo;
