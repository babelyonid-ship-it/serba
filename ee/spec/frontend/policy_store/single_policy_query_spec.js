import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import singlePolicyQuery from 'ee/policy_store/single_policy_query';
import getPolicyStorePolicies from 'ee/policy_store/graphql/get_policy_store_policies.query.graphql';
import getNamespacePolicyStorePolicies from 'ee/policy_store/graphql/get_namespace_policy_store_policies.query.graphql';
import { mockGraphqlPolicy, mockNamespacePoliciesResponse } from './mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

describe('singlePolicyQuery', () => {
  let wrapper;
  let policyHandler;
  let namespacePolicyHandler;

  const notFoundResponse = {
    data: {
      organization: {
        __typename: 'Organization',
        id: 'gid://gitlab/Organizations::Organization/1',
        policyStore: {
          __typename: 'PolicyStore',
          policies: {
            __typename: 'GovernPolicyConnection',
            nodes: [],
            pageInfo: { __typename: 'PageInfo', hasNextPage: false, endCursor: null },
          },
          triggers: [],
        },
      },
    },
  };

  // Renders the policy and the flag so the specs assert what a template shows.
  const host = {
    name: 'SinglePolicyQueryHost',
    inject: ['organizationId', 'namespacePath', 'namespaceType', 'policyId'],
    data() {
      return { policy: null, policyError: false };
    },
    apollo: {
      policy: singlePolicyQuery,
    },
    render(h) {
      return h('div', [
        h('span', { attrs: { 'data-testid': 'policy' } }, this.policy ? this.policy.name : 'null'),
        h('span', { attrs: { 'data-testid': 'policy-error' } }, String(this.policyError)),
      ]);
    },
  };

  const findPolicy = () => wrapper.findByTestId('policy').text();
  const findPolicyError = () => wrapper.findByTestId('policy-error').text();

  const createComponent = async ({ policyId = '7', provide = {} } = {}) => {
    wrapper = shallowMountExtended(host, {
      provide: {
        organizationId: '1',
        namespacePath: '',
        namespaceType: 'organization',
        policyId,
        ...provide,
      },
      apolloProvider: createMockApollo([
        [getPolicyStorePolicies, policyHandler],
        [getNamespacePolicyStorePolicies, namespacePolicyHandler],
      ]),
    });
    await waitForPromises();
  };

  beforeEach(() => {
    policyHandler = jest.fn().mockResolvedValue(notFoundResponse);
    namespacePolicyHandler = jest
      .fn()
      .mockResolvedValue(mockNamespacePoliciesResponse([mockGraphqlPolicy()]));
  });

  describe('when the policy is not found', () => {
    // Not found is not a fault, so the query sets no flag and reports nothing.
    beforeEach(async () => {
      await createComponent();
    });

    it('leaves the policy null without an error or a report', () => {
      expect(policyHandler).toHaveBeenCalledWith({
        id: 'gid://gitlab/Organizations::Organization/1',
        ids: ['7'],
      });
      expect(findPolicy()).toBe('null');
      expect(findPolicyError()).toBe('false');
      expect(Sentry.captureException).not.toHaveBeenCalled();
    });
  });

  describe('when the request fails', () => {
    let error;

    beforeEach(async () => {
      error = new Error('API is down');
      policyHandler.mockRejectedValue(error);

      await createComponent();
    });

    it('sets policyError and reports the error', () => {
      expect(findPolicyError()).toBe('true');
      expect(Sentry.captureException).toHaveBeenCalledWith(error);
    });
  });

  it('reads the policy of a group through its namespace by full path', async () => {
    await createComponent({
      provide: { namespacePath: 'my-org/my-group', namespaceType: 'group' },
    });

    expect(namespacePolicyHandler).toHaveBeenCalledWith({
      fullPath: 'my-org/my-group',
      ids: ['7'],
    });
    expect(policyHandler).not.toHaveBeenCalled();
    expect(findPolicy()).toBe(mockGraphqlPolicy().name);
    expect(findPolicyError()).toBe('false');
  });

  it('builds namespace variables for a project', () => {
    const variables = singlePolicyQuery.variables.call({
      namespaceType: 'project',
      namespacePath: 'my-org/my-group/my-project',
      organizationId: '1',
      policyId: '7',
    });

    expect(variables).toEqual({ fullPath: 'my-org/my-group/my-project', ids: ['7'] });
  });

  // A malformed id would fail the request.
  // Skipping it leaves the policy null, which the host reads as not found.
  it('skips the request and leaves the host state alone for an invalid id', async () => {
    await createComponent({ policyId: 'abc' });

    expect(policyHandler).not.toHaveBeenCalled();
    expect(findPolicy()).toBe('null');
    expect(findPolicyError()).toBe('false');
    expect(Sentry.captureException).not.toHaveBeenCalled();
  });

  describe('when there is no id to resolve', () => {
    beforeEach(async () => {
      await createComponent({ policyId: '' });
    });

    it('skips the request without an error', () => {
      expect(policyHandler).not.toHaveBeenCalled();
      expect(findPolicyError()).toBe('false');
    });
  });
});
