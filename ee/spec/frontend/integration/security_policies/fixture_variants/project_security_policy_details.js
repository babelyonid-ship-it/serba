import { defineFixtureVariants } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/project_security_policy_details.query.graphql.json';
import pipelineExecution from 'test_fixtures/graphql/security_policies/integration/project_security_policy_details_pipeline_execution.query.graphql.json';

// The drawer filters the details query by policy type. BASE answers approval policies and
// PIPELINE_EXECUTION answers pipeline execution ones; other types fall back to list data.
export default defineFixtureVariants({
  query: 'projectSecurityPolicyDetails',
  variants: {
    BASE: base,
    PIPELINE_EXECUTION: pipelineExecution,
  },
});
