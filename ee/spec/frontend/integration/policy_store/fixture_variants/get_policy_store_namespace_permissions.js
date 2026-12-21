import { defineFixtureVariants } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/policy_store/integration/get_policy_store_namespace_permissions.query.graphql.json';
import cannotCreate from 'test_fixtures/graphql/policy_store/integration/variants/get_policy_store_namespace_permissions_cannot_create.query.graphql.json';

// CANNOT_CREATE is recorded as an auditor, who reads the store but cannot write it.
export default defineFixtureVariants({
  query: 'getPolicyStoreNamespacePermissions',
  variants: {
    BASE: base,
    CANNOT_CREATE: cannotCreate,
  },
});
