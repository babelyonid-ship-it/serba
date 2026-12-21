import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import waitForPromises from 'helpers/wait_for_promises';
import { useFakeDate } from 'helpers/fake_date';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import * as evaluations from 'ee/policy_store/evaluations';
import App from 'ee/policy_store/components/list/app.vue';
import ListWrapper from 'ee/policy_store/components/list/list_wrapper.vue';
import getPolicyStorePolicies from 'ee/policy_store/graphql/get_policy_store_policies.query.graphql';
import getNamespacePolicyStorePolicies from 'ee/policy_store/graphql/get_namespace_policy_store_policies.query.graphql';
import getPolicyEvaluationsCount from 'ee/policy_store/graphql/get_policy_evaluations_count.query.graphql';
import getNamespacePolicyEvaluationsCount from 'ee/policy_store/graphql/get_namespace_policy_evaluations_count.query.graphql';
import getPolicyStoreNamespacePermissions from 'ee/policy_store/graphql/get_policy_store_namespace_permissions.query.graphql';
import { createPolicyStoreMockApollo } from '../../mock_apollo';
import {
  mockGraphqlPolicy,
  mockListPolicy,
  mockRemoteTriggers,
  mockOrganizationPoliciesResponse,
  mockNamespacePoliciesResponse,
  mockOrganizationInactiveStoreResponse,
  mockNamespaceInactiveStoreResponse,
  mockOrganizationEvaluationsCountResponse,
  mockNamespaceEvaluationsCountResponse,
} from '../../mock_data';

Vue.use(VueApollo);
jest.mock('~/sentry/sentry_browser_wrapper');

const mockNamespacePermissionsResponse = (createGovernPolicy) => ({
  data: {
    namespace: {
      __typename: 'Namespace',
      id: 'gid://gitlab/Group/1',
      userPermissions: { __typename: 'NamespacePermissions', createGovernPolicy },
    },
  },
});

describe('PolicyStoreListRoot', () => {
  let wrapper;

  const findList = () => wrapper.findComponent(ListWrapper);
  const findError = () => wrapper.findComponent(GlAlert);

  const createComponent = ({
    handler,
    evaluationsHandler = jest.fn().mockResolvedValue(mockOrganizationEvaluationsCountResponse(0)),
    provide = {},
  } = {}) => {
    wrapper = shallowMount(App, {
      apolloProvider: createPolicyStoreMockApollo([
        [getPolicyStorePolicies, handler],
        [getPolicyEvaluationsCount, evaluationsHandler],
      ]),
      provide: { organizationId: '1', namespaceType: 'organization', ...provide },
    });
  };

  const createGroupComponent = ({
    handler,
    evaluationsHandler = jest.fn().mockResolvedValue(mockNamespaceEvaluationsCountResponse(0)),
    permissionsHandler = jest.fn().mockResolvedValue(mockNamespacePermissionsResponse(true)),
    provide = {},
  } = {}) => {
    wrapper = shallowMount(App, {
      apolloProvider: createPolicyStoreMockApollo([
        [getNamespacePolicyStorePolicies, handler],
        [getNamespacePolicyEvaluationsCount, evaluationsHandler],
        [getPolicyStoreNamespacePermissions, permissionsHandler],
      ]),
      provide: {
        organizationId: '1',
        namespacePath: 'my-org/my-group',
        namespaceType: 'group',
        ...provide,
      },
    });
  };

  it('fetches the organization policies and passes them to the list with a detail path', async () => {
    const handler = jest
      .fn()
      .mockResolvedValue(
        mockOrganizationPoliciesResponse([
          mockGraphqlPolicy(),
          mockGraphqlPolicy({ id: '2', name: 'Merge gate' }),
        ]),
      );

    createComponent({ handler, provide: { listPath: '/-/security/policy_store' } });
    await waitForPromises();

    expect(handler).toHaveBeenCalledWith({
      id: 'gid://gitlab/Organizations::Organization/1',
      first: 20,
    });
    expect(findList().props('policies')).toEqual([
      mockListPolicy({ detailPath: '/-/security/policy_store/7' }),
      mockListPolicy({ id: '2', name: 'Merge gate', detailPath: '/-/security/policy_store/2' }),
    ]);
    expect(findList().props('recentEvaluations')).toBe(0);
    expect(findList().props('loading')).toBe(false);
    expect(findError().exists()).toBe(false);
  });

  it('labels a trigger the local catalog does not know with the API-provided name, then the raw id', async () => {
    const handler = jest
      .fn()
      .mockResolvedValue(
        mockOrganizationPoliciesResponse(
          [
            mockGraphqlPolicy({ triggerType: 'merge_requested' }),
            mockGraphqlPolicy({ id: '2', triggerType: 'unknown_trigger' }),
          ],
          [{ __typename: 'PolicyStoreTrigger', id: 'merge_requested', name: 'Merge Request' }],
        ),
      );

    createComponent({ handler });
    await waitForPromises();

    expect(findList().props('policies')).toEqual([
      mockListPolicy({ trigger_type: 'merge_requested', type: 'Merge Request' }),
      mockListPolicy({ id: '2', trigger_type: 'unknown_trigger', type: 'unknown_trigger' }),
    ]);
  });

  describe('when the response carries no triggers', () => {
    beforeEach(async () => {
      const handler = jest
        .fn()
        .mockResolvedValue(
          mockOrganizationPoliciesResponse(
            [mockGraphqlPolicy(), mockGraphqlPolicy({ id: '2', triggerType: 'merge_requested' })],
            null,
          ),
        );

      createComponent({ handler });
      await waitForPromises();
    });

    it('falls back to the local catalog label', () => {
      expect(findList().props('policies')).toEqual([
        mockListPolicy(),
        mockListPolicy({ id: '2', trigger_type: 'merge_requested', type: 'merge_requested' }),
      ]);
    });
  });

  describe('when the policy has no scope', () => {
    beforeEach(async () => {
      const handler = jest
        .fn()
        .mockResolvedValue(
          mockOrganizationPoliciesResponse([mockGraphqlPolicy({ policyScope: null })]),
        );

      createComponent({ handler });
      await waitForPromises();
    });

    it('counts no scoped projects', () => {
      expect(findList().props('policies')).toEqual([mockListPolicy({ scopedProjectsCount: 0 })]);
    });
  });

  describe('load more', () => {
    const firstPage = mockOrganizationPoliciesResponse([mockGraphqlPolicy()], mockRemoteTriggers, {
      hasNextPage: true,
      endCursor: 'cursor-1',
    });
    const secondPage = mockOrganizationPoliciesResponse([
      mockGraphqlPolicy({ id: '2', name: 'Merge gate' }),
    ]);

    it('offers to load more only while the connection reports a next page', async () => {
      createComponent({ handler: jest.fn().mockResolvedValue(secondPage) });
      await waitForPromises();

      expect(findList().props('hasNextPage')).toBe(false);
    });

    describe('when the connection reports a next page', () => {
      let handler;

      beforeEach(async () => {
        handler = jest.fn().mockResolvedValueOnce(firstPage).mockResolvedValueOnce(secondPage);

        createComponent({ handler });
        await waitForPromises();
      });

      it('appends the next page to the loaded rows once the list asks for more', async () => {
        expect(findList().props('hasNextPage')).toBe(true);

        findList().vm.$emit('load-more');
        await nextTick();

        expect(findList().props('loadingMore')).toBe(true);
        expect(findList().props('loading')).toBe(false);

        await waitForPromises();

        expect(handler).toHaveBeenLastCalledWith({
          id: 'gid://gitlab/Organizations::Organization/1',
          first: 20,
          after: 'cursor-1',
        });
        expect(findList().props('policies')).toEqual([
          mockListPolicy(),
          mockListPolicy({ id: '2', name: 'Merge gate' }),
        ]);
        expect(findList().props('hasNextPage')).toBe(false);
        expect(findList().props('loadingMore')).toBe(false);
      });
    });

    it('requests each further page from the cursor the previous one returned', async () => {
      const handler = jest
        .fn()
        .mockResolvedValueOnce(firstPage)
        .mockResolvedValueOnce(
          mockOrganizationPoliciesResponse(
            [mockGraphqlPolicy({ id: '2', name: 'Merge gate' })],
            mockRemoteTriggers,
            {
              hasNextPage: true,
              endCursor: 'cursor-2',
            },
          ),
        )
        .mockResolvedValueOnce(
          mockOrganizationPoliciesResponse([mockGraphqlPolicy({ id: '3', name: 'Release gate' })]),
        );

      createComponent({ handler });
      await waitForPromises();

      findList().vm.$emit('load-more');
      await waitForPromises();
      findList().vm.$emit('load-more');
      await waitForPromises();

      expect(handler).toHaveBeenCalledTimes(3);
      expect(handler).toHaveBeenLastCalledWith({
        id: 'gid://gitlab/Organizations::Organization/1',
        first: 20,
        after: 'cursor-2',
      });
      expect(findList().props('policies')).toEqual([
        mockListPolicy(),
        mockListPolicy({ id: '2', name: 'Merge gate' }),
        mockListPolicy({ id: '3', name: 'Release gate' }),
      ]);
      expect(findList().props('hasNextPage')).toBe(false);
    });

    it('drops a row the shifting page boundary repeats', async () => {
      const handler = jest
        .fn()
        .mockResolvedValueOnce(firstPage)
        .mockResolvedValueOnce(
          mockOrganizationPoliciesResponse([
            mockGraphqlPolicy(),
            mockGraphqlPolicy({ id: '2', name: 'Merge gate' }),
          ]),
        );

      createComponent({ handler });
      await waitForPromises();

      findList().vm.$emit('load-more');
      await waitForPromises();

      expect(findList().props('policies')).toEqual([
        mockListPolicy(),
        mockListPolicy({ id: '2', name: 'Merge gate' }),
      ]);
    });

    describe('when more rows were loaded', () => {
      let handler;

      beforeEach(async () => {
        handler = jest
          .fn()
          .mockResolvedValueOnce(firstPage)
          .mockResolvedValueOnce(secondPage)
          .mockResolvedValueOnce(firstPage);

        createComponent({ handler });
        await waitForPromises();

        findList().vm.$emit('load-more');
        await waitForPromises();
      });

      it('starts over from the first page after a retry', async () => {
        expect(findList().props('policies')).toHaveLength(2);

        wrapper.vm.$apollo.queries.policies.refetch();
        await waitForPromises();

        expect(handler).toHaveBeenLastCalledWith({
          id: 'gid://gitlab/Organizations::Organization/1',
          first: 20,
        });
        expect(findList().props('policies')).toEqual([mockListPolicy()]);
        expect(findList().props('hasNextPage')).toBe(true);
      });
    });

    describe('when loading more fails', () => {
      let handler;

      beforeEach(async () => {
        handler = jest
          .fn()
          .mockResolvedValueOnce(firstPage)
          .mockRejectedValueOnce(new Error('API is down'))
          .mockResolvedValueOnce(
            mockOrganizationPoliciesResponse(
              [mockGraphqlPolicy({ id: '2', name: 'Merge gate' })],
              mockRemoteTriggers,
              {
                hasNextPage: true,
                endCursor: 'cursor-2',
              },
            ),
          );

        createComponent({ handler });
        await waitForPromises();

        findList().vm.$emit('load-more');
        await waitForPromises();
      });

      it('keeps the loaded rows and retries the same page', async () => {
        expect(findError().text()).toContain(
          'The policies could not be fetched from the Policy Store API.',
        );
        expect(findList().props('policies')).toEqual([mockListPolicy()]);
        // The alert's Retry owns the retry while it shows, so the button steps aside.
        expect(findList().props('hasNextPage')).toBe(false);
        expect(findList().props('loadingMore')).toBe(false);
        expect(Sentry.captureException).toHaveBeenCalledTimes(1);

        findError().vm.$emit('primary-action');
        await waitForPromises();

        expect(handler).toHaveBeenLastCalledWith({
          id: 'gid://gitlab/Organizations::Organization/1',
          first: 20,
          after: 'cursor-1',
        });
        expect(findError().exists()).toBe(false);
        expect(findList().props('policies')).toEqual([
          mockListPolicy(),
          mockListPolicy({ id: '2', name: 'Merge gate' }),
        ]);
        expect(findList().props('hasNextPage')).toBe(true);
      });
    });
  });

  it('marks the list as loading while the query is in flight', () => {
    createComponent({ handler: jest.fn().mockReturnValue(new Promise(() => {})) });

    expect(findList().props('loading')).toBe(true);
  });

  describe('when no list path is provided', () => {
    beforeEach(async () => {
      createComponent({
        handler: jest
          .fn()
          .mockResolvedValue(mockOrganizationPoliciesResponse([mockGraphqlPolicy()])),
      });
      await waitForPromises();
    });

    it('leaves the detail path blank', () => {
      expect(findList().props('policies')).toEqual([mockListPolicy()]);
    });
  });

  it('passes the new policy path to the list', async () => {
    createComponent({
      handler: jest.fn().mockResolvedValue(mockOrganizationPoliciesResponse([])),
      provide: { newPolicyPath: '/-/security/policy_store/new' },
    });
    await waitForPromises();

    expect(findList().props('newPolicyPath')).toBe('/-/security/policy_store/new');
  });

  describe('when the query fails', () => {
    beforeEach(async () => {
      createComponent({ handler: jest.fn().mockRejectedValue(new Error('API is down')) });
      await waitForPromises();
    });

    it('shows the error alert and reports to Sentry', () => {
      expect(findError().text()).toContain(
        'The policies could not be fetched from the Policy Store API.',
      );
      expect(findList().props('policies')).toEqual([]);
      expect(findList().props('error')).toBe(true);
      expect(findList().props('loading')).toBe(false);
      expect(Sentry.captureException).toHaveBeenCalledTimes(1);
      expect(Sentry.captureException).toHaveBeenCalledWith(
        expect.objectContaining({ message: expect.stringContaining('API is down') }),
      );
    });
  });

  it('clears previously loaded rows after a refetch fails', async () => {
    const handler = jest
      .fn()
      .mockResolvedValueOnce(mockOrganizationPoliciesResponse([mockGraphqlPolicy()]))
      .mockRejectedValue(new Error('API is down'));

    createComponent({ handler });
    await waitForPromises();

    expect(findList().props('policies')).toEqual([mockListPolicy()]);

    wrapper.vm.$apollo.queries.policies.refetch().catch(() => {});
    await waitForPromises();

    expect(findList().props('policies')).toEqual([]);
    expect(findList().props('error')).toBe(true);
  });

  describe('when the query failed once', () => {
    let handler;

    beforeEach(async () => {
      handler = jest
        .fn()
        .mockRejectedValueOnce(new Error('API is down'))
        .mockResolvedValue(mockOrganizationPoliciesResponse([mockGraphqlPolicy()]));

      createComponent({ handler });
      await waitForPromises();
    });

    it('refetches on the Retry button of the error alert', async () => {
      expect(findError().props('primaryButtonText')).toBe('Retry');

      findError().vm.$emit('primary-action');
      await waitForPromises();

      expect(handler).toHaveBeenCalledTimes(2);
      expect(findList().props('policies')).toEqual([mockListPolicy()]);
      expect(findError().exists()).toBe(false);
    });
  });

  // The resolver nulls the field instead of raising when the viewer lacks
  // read_govern_policy or the experiment is off, so a null payload is the only
  // permission signal the read API gives.
  describe.each([
    ['the policies are null', mockOrganizationPoliciesResponse(null)],
    ['the policy store is null', mockOrganizationInactiveStoreResponse()],
    ['the organization is null', { data: { organization: null } }],
  ])('when %s', (_, response) => {
    beforeEach(async () => {
      createComponent({ handler: jest.fn().mockResolvedValue(response) });
      await waitForPromises();
    });

    it('shows a permission message and skips Sentry', () => {
      expect(findError().text()).toContain('You do not have permission to view the policies.');
      expect(findError().props('primaryButtonText')).toBe(null);
      expect(findList().props('policies')).toEqual([]);
      expect(Sentry.captureException).not.toHaveBeenCalled();
    });
  });

  // Both containers share the stat's behaviour; the table keeps the two suites
  // from drifting apart.
  describe.each`
    context           | create                  | response                            | countResponse                               | scope
    ${'organization'} | ${createComponent}      | ${mockOrganizationPoliciesResponse} | ${mockOrganizationEvaluationsCountResponse} | ${{ id: 'gid://gitlab/Organizations::Organization/1' }}
    ${'group'}        | ${createGroupComponent} | ${mockNamespacePoliciesResponse}    | ${mockNamespaceEvaluationsCountResponse}    | ${{ fullPath: 'my-org/my-group' }}
  `('recent evaluations in $context context', ({ create, response, countResponse, scope }) => {
    useFakeDate(2026, 8, 9);

    const createWithEvaluations = (evaluationsHandler) => {
      create({
        handler: jest.fn().mockResolvedValue(response([mockGraphqlPolicy()])),
        evaluationsHandler,
      });

      return waitForPromises();
    };

    it('reads the count of evaluations recorded in the last seven days', async () => {
      const evaluationsHandler = jest.fn().mockResolvedValue(countResponse(3));

      await createWithEvaluations(evaluationsHandler);

      expect(evaluationsHandler).toHaveBeenCalledWith({
        ...scope,
        evaluatedAfter: '2026-09-03T00:00:00.000Z',
        limit: 1000,
      });
      expect(findList().props('recentEvaluations')).toBe(3);
    });

    it('marks the stat loading until the count arrives', async () => {
      create({
        handler: jest.fn().mockResolvedValue(response([mockGraphqlPolicy()])),
        evaluationsHandler: jest.fn().mockResolvedValue(countResponse(3)),
      });

      expect(findList().props('recentEvaluationsLoading')).toBe(true);

      await waitForPromises();

      expect(findList().props('recentEvaluationsLoading')).toBe(false);
    });

    it('reads an unreadable connection as unknown rather than zero', async () => {
      await createWithEvaluations(jest.fn().mockResolvedValue(countResponse(null)));

      expect(findList().props('recentEvaluations')).toBe(null);
      expect(Sentry.captureException).not.toHaveBeenCalled();
    });

    describe('when the count fails', () => {
      // The stat must not take the page down with it, and must not answer with a
      // confident zero: the policies query owns the error state.
      let error;

      beforeEach(async () => {
        error = new Error('Evaluations are down');

        await createWithEvaluations(jest.fn().mockRejectedValue(error));
      });

      it('leaves the list intact and reports to Sentry', () => {
        expect(Sentry.captureException).toHaveBeenCalledWith(error);
        expect(findList().props('recentEvaluations')).toBe(null);
        expect(findList().props('policies')).toEqual([mockListPolicy()]);
        expect(findError().exists()).toBe(false);
      });
    });

    describe('when the user retries', () => {
      let evaluationsHandler;

      beforeEach(async () => {
        evaluationsHandler = jest
          .fn()
          .mockRejectedValueOnce(new Error('Evaluations are down'))
          .mockResolvedValue(countResponse(5));

        create({
          handler: jest
            .fn()
            .mockRejectedValueOnce(new Error('down'))
            .mockResolvedValue(response([mockGraphqlPolicy()])),
          evaluationsHandler,
        });
        await waitForPromises();

        findError().vm.$emit('primary-action');
        await waitForPromises();
      });

      it('refetches the count', () => {
        expect(evaluationsHandler).toHaveBeenCalledTimes(2);
        expect(findList().props('recentEvaluations')).toBe(5);
      });
    });

    // A bare refetch() reuses the variables computed at mount, so without
    // passing them again a tab left open overnight keeps asking for yesterday.
    it('recomputes the window on retry rather than reusing the one from mount', async () => {
      let windowStart = '2026-09-03T00:00:00.000Z';
      jest.spyOn(evaluations, 'startOfReportingWindow').mockImplementation(() => windowStart);

      const evaluationsHandler = jest
        .fn()
        .mockRejectedValueOnce(new Error('Evaluations are down'))
        .mockResolvedValue(countResponse(5));

      create({
        handler: jest
          .fn()
          .mockRejectedValueOnce(new Error('down'))
          .mockResolvedValue(response([mockGraphqlPolicy()])),
        evaluationsHandler,
      });
      await waitForPromises();

      windowStart = '2026-09-04T00:00:00.000Z';
      findError().vm.$emit('primary-action');
      await waitForPromises();

      expect(evaluationsHandler).toHaveBeenLastCalledWith({
        ...scope,
        evaluatedAfter: '2026-09-04T00:00:00.000Z',
        limit: 1000,
      });
    });

    describe('when the policies read fails but the count loaded', () => {
      // Apollo re-emits the last good count after a failed refetch, so the error
      // hook has to clear it rather than leave a number nobody can vouch for.
      beforeEach(async () => {
        create({
          handler: jest
            .fn()
            .mockRejectedValueOnce(new Error('down'))
            .mockResolvedValue(response([mockGraphqlPolicy()])),
          evaluationsHandler: jest
            .fn()
            .mockResolvedValueOnce(countResponse(5))
            .mockRejectedValue(new Error('Evaluations are down')),
        });
        await waitForPromises();
      });

      it('drops a count it already showed after a later read fails', async () => {
        expect(findList().props('recentEvaluations')).toBe(5);

        findError().vm.$emit('primary-action');
        await waitForPromises();

        expect(findList().props('recentEvaluations')).toBe(null);
      });
    });

    describe('when Load more and the count both failed', () => {
      // Retry serves a failed page first; the stat must not be left behind.
      let evaluationsHandler;

      beforeEach(async () => {
        evaluationsHandler = jest
          .fn()
          .mockRejectedValueOnce(new Error('Evaluations are down'))
          .mockResolvedValue(countResponse(5));
        const handler = jest
          .fn()
          .mockResolvedValueOnce(
            response([mockGraphqlPolicy()], mockRemoteTriggers, {
              hasNextPage: true,
              endCursor: 'cursor-1',
            }),
          )
          .mockRejectedValueOnce(new Error('API is down'))
          .mockResolvedValue(response([mockGraphqlPolicy({ id: '2', name: 'Merge gate' })]));

        create({ handler, evaluationsHandler });
        await waitForPromises();

        findList().vm.$emit('load-more');
        await waitForPromises();
      });

      it('refetches a failed count on retry', async () => {
        expect(findList().props('recentEvaluations')).toBe(null);

        findError().vm.$emit('primary-action');
        await waitForPromises();

        expect(evaluationsHandler).toHaveBeenCalledTimes(2);
        expect(findList().props('recentEvaluations')).toBe(5);
        expect(findList().props('policies')).toEqual([
          mockListPolicy(),
          mockListPolicy({ id: '2', name: 'Merge gate' }),
        ]);
      });
    });
  });

  describe('when in group context', () => {
    it('fetches the group policies through its namespace', async () => {
      const handler = jest
        .fn()
        .mockResolvedValue(mockNamespacePoliciesResponse([mockGraphqlPolicy()]));

      createGroupComponent({ handler, provide: { listPath: '/-/security/policy_store' } });
      await waitForPromises();

      expect(handler).toHaveBeenCalledWith({ fullPath: 'my-org/my-group', first: 20 });
      expect(findList().props('policies')).toEqual([
        mockListPolicy({ detailPath: '/-/security/policy_store/7' }),
      ]);
      expect(findError().exists()).toBe(false);
    });

    // The triggers arrive with the policies write and the count with the
    // evaluations write; if the later write dropped the triggers, it would cost
    // a second policies read and, until it lands, the raw id as the label. Only
    // an id the local catalog can never know proves the label came from the store.
    it('keeps the store-provided trigger label once the evaluations count lands', async () => {
      const handler = jest
        .fn()
        .mockResolvedValue(
          mockNamespacePoliciesResponse(
            [mockGraphqlPolicy({ triggerType: 'remote_only_trigger' })],
            [{ __typename: 'PolicyStoreTrigger', id: 'remote_only_trigger', name: 'Remote only' }],
          ),
        );

      createGroupComponent({
        handler,
        evaluationsHandler: jest.fn().mockResolvedValue(mockNamespaceEvaluationsCountResponse(3)),
      });
      await waitForPromises();
      // Apollo notifies the other watcher of a cache change on a zero timer.
      jest.runOnlyPendingTimers();
      await waitForPromises();

      expect(handler).toHaveBeenCalledTimes(1);
      expect(findList().props('recentEvaluations')).toBe(3);
      expect(findList().props('policies')).toEqual([
        mockListPolicy({ trigger_type: 'remote_only_trigger', type: 'Remote only' }),
      ]);
    });

    const deniedResponse = mockNamespaceInactiveStoreResponse();

    describe('when the group policy store is null', () => {
      // One resolver nulls policyStore for every query on the page, so the
      // policies and evaluations responses are normally denied together.
      beforeEach(async () => {
        createGroupComponent({
          handler: jest.fn().mockResolvedValue(mockNamespaceInactiveStoreResponse()),
          evaluationsHandler: jest.fn().mockResolvedValue(deniedResponse),
        });
        await waitForPromises();
      });

      it('shows a permission message and an unknown count', () => {
        expect(findError().text()).toContain('You do not have permission to view the policies.');
        expect(findList().props('policies')).toEqual([]);
        expect(findList().props('recentEvaluations')).toBe(null);
        expect(Sentry.captureException).not.toHaveBeenCalled();
      });
    });

    describe('when the evaluations read is still pending', () => {
      // The experiment flag is read per request, so a flip between the two reads
      // can deny only the later one. Both write the same policyStore; the cache
      // merge rule must not let that null replace the policies the earlier read
      // returned. The denial is held back so it is the later write.
      let denyEvaluations;

      beforeEach(async () => {
        const evaluationsHandler = jest.fn().mockReturnValue(
          new Promise((resolve) => {
            denyEvaluations = () => resolve(deniedResponse);
          }),
        );

        createGroupComponent({
          handler: jest
            .fn()
            .mockResolvedValue(mockNamespacePoliciesResponse([mockGraphqlPolicy()])),
          evaluationsHandler,
        });
        await waitForPromises();
      });

      it('keeps the policies if only the later evaluations read is denied', async () => {
        expect(findList().props('policies')).toEqual([mockListPolicy()]);

        denyEvaluations();
        await waitForPromises();
        // Apollo notifies the other watcher of a cache change on a zero timer.
        jest.runOnlyPendingTimers();
        await waitForPromises();

        expect(findError().exists()).toBe(false);
        expect(findList().props('policies')).toEqual([mockListPolicy()]);
        expect(findList().props('recentEvaluations')).toBe(null);
        expect(Sentry.captureException).not.toHaveBeenCalled();
      });
    });

    describe('load more', () => {
      const firstPage = mockNamespacePoliciesResponse([mockGraphqlPolicy()], mockRemoteTriggers, {
        hasNextPage: true,
        endCursor: 'cursor-1',
      });
      const secondPage = mockNamespacePoliciesResponse([
        mockGraphqlPolicy({ id: '2', name: 'Merge gate' }),
      ]);

      describe('when the connection reports a next page', () => {
        let handler;

        beforeEach(async () => {
          handler = jest.fn().mockResolvedValueOnce(firstPage).mockResolvedValueOnce(secondPage);

          createGroupComponent({ handler });
          await waitForPromises();
        });

        it('appends the next page to the loaded rows once the list asks for more', async () => {
          expect(findList().props('hasNextPage')).toBe(true);

          findList().vm.$emit('load-more');
          await waitForPromises();

          expect(handler).toHaveBeenLastCalledWith({
            fullPath: 'my-org/my-group',
            first: 20,
            after: 'cursor-1',
          });
          expect(findList().props('policies')).toEqual([
            mockListPolicy(),
            mockListPolicy({ id: '2', name: 'Merge gate' }),
          ]);
          expect(findList().props('hasNextPage')).toBe(false);
          expect(findList().props('loadingMore')).toBe(false);
        });
      });

      it('drops a row the shifting page boundary repeats', async () => {
        const handler = jest
          .fn()
          .mockResolvedValueOnce(firstPage)
          .mockResolvedValueOnce(
            mockNamespacePoliciesResponse([
              mockGraphqlPolicy(),
              mockGraphqlPolicy({ id: '2', name: 'Merge gate' }),
            ]),
          );

        createGroupComponent({ handler });
        await waitForPromises();

        findList().vm.$emit('load-more');
        await waitForPromises();

        expect(findList().props('policies')).toEqual([
          mockListPolicy(),
          mockListPolicy({ id: '2', name: 'Merge gate' }),
        ]);
      });

      describe('when loading more fails', () => {
        beforeEach(async () => {
          const handler = jest
            .fn()
            .mockResolvedValueOnce(firstPage)
            .mockRejectedValueOnce(new Error('API is down'));

          createGroupComponent({ handler });
          await waitForPromises();

          findList().vm.$emit('load-more');
          await waitForPromises();
        });

        it('keeps the loaded rows and shows the error alert', () => {
          expect(findError().text()).toContain(
            'The policies could not be fetched from the Policy Store API.',
          );
          expect(findList().props('policies')).toEqual([mockListPolicy()]);
          expect(findList().props('hasNextPage')).toBe(false);
          expect(findList().props('loadingMore')).toBe(false);
          expect(Sentry.captureException).toHaveBeenCalledTimes(1);
        });
      });
    });
  });

  // Only the group page has both paths; the organization still provides the
  // permission itself and the project offers no create path.
  describe('create permission', () => {
    const NEW_POLICY_PATH = '/groups/my-org/my-group/-/security/policy_store/new';
    const policiesHandler = () =>
      jest.fn().mockResolvedValue(mockNamespacePoliciesResponse([mockGraphqlPolicy()]));

    const createGroupListWithCreatePath = ({ permissionsHandler } = {}) =>
      createGroupComponent({
        handler: policiesHandler(),
        permissionsHandler,
        provide: { newPolicyPath: NEW_POLICY_PATH },
      });

    describe('on the group list', () => {
      let permissionsHandler;

      const mountWithPermission = async (handler) => {
        permissionsHandler = handler;
        createGroupListWithCreatePath({ permissionsHandler });
        await waitForPromises();
      };

      describe('with the permission granted', () => {
        beforeEach(() =>
          mountWithPermission(jest.fn().mockResolvedValue(mockNamespacePermissionsResponse(true))),
        );

        it('reads the permission for the page namespace and offers create', () => {
          expect(permissionsHandler).toHaveBeenCalledTimes(1);
          expect(permissionsHandler).toHaveBeenCalledWith({ fullPath: 'my-org/my-group' });
          expect(findList().props('canCreatePolicy')).toBe(true);
        });
      });

      describe('with the permission not granted', () => {
        beforeEach(() =>
          mountWithPermission(jest.fn().mockResolvedValue(mockNamespacePermissionsResponse(false))),
        );

        it('lists the policies and offers no create', () => {
          expect(permissionsHandler).toHaveBeenCalledTimes(1);
          expect(findList().props('canCreatePolicy')).toBe(false);
          expect(findList().props('policies')).toEqual([mockListPolicy()]);
        });
      });

      describe('with a null namespace', () => {
        beforeEach(() =>
          mountWithPermission(jest.fn().mockResolvedValue({ data: { namespace: null } })),
        );

        it('offers no create and reports nothing', () => {
          expect(permissionsHandler).toHaveBeenCalledTimes(1);
          expect(findList().props('canCreatePolicy')).toBe(false);
          expect(Sentry.captureException).not.toHaveBeenCalled();
        });
      });

      describe('with a failed permission read', () => {
        beforeEach(() => mountWithPermission(jest.fn().mockRejectedValue(new Error('network'))));

        it('offers no create, reports to Sentry and leaves the page error to the policies read', () => {
          expect(permissionsHandler).toHaveBeenCalledTimes(1);
          expect(findList().props('canCreatePolicy')).toBe(false);
          expect(Sentry.captureException).toHaveBeenCalledTimes(1);
          expect(findError().exists()).toBe(false);
          expect(findList().props('error')).toBe(false);
          expect(findList().props('policies')).toEqual([mockListPolicy()]);
        });
      });

      describe('with the permission and policies reads both failing once', () => {
        beforeEach(async () => {
          permissionsHandler = jest
            .fn()
            .mockRejectedValueOnce(new Error('network'))
            .mockResolvedValue(mockNamespacePermissionsResponse(true));
          createGroupComponent({
            handler: jest
              .fn()
              .mockRejectedValueOnce(new Error('network'))
              .mockResolvedValue(mockNamespacePoliciesResponse([mockGraphqlPolicy()])),
            permissionsHandler,
            provide: { newPolicyPath: NEW_POLICY_PATH },
          });
          await waitForPromises();
        });

        it('reads the permission again on retry and offers create', async () => {
          expect(findList().props('canCreatePolicy')).toBe(false);

          findError().vm.$emit('primary-action');
          await waitForPromises();

          expect(permissionsHandler).toHaveBeenCalledTimes(2);
          expect(findList().props('canCreatePolicy')).toBe(true);
        });
      });

      describe('with the permission read in flight', () => {
        let grant;

        beforeEach(() =>
          mountWithPermission(
            jest.fn().mockReturnValue(
              new Promise((resolve) => {
                grant = () => resolve(mockNamespacePermissionsResponse(true));
              }),
            ),
          ),
        );

        it('keeps the list loading until the permission read settles', async () => {
          expect(findList().props('policies')).toEqual([mockListPolicy()]);
          expect(findList().props('loading')).toBe(true);
          expect(findList().props('canCreatePolicy')).toBe(false);

          grant();
          await waitForPromises();

          expect(findList().props('loading')).toBe(false);
          expect(findList().props('canCreatePolicy')).toBe(true);
        });
      });
    });

    describe.each`
      level             | namespaceType     | handlers                                                                             | provide
      ${'organization'} | ${'organization'} | ${[getPolicyStorePolicies, mockOrganizationPoliciesResponse([mockGraphqlPolicy()])]} | ${{ canCreatePolicy: true, newPolicyPath: '/-/security/policy_store/new' }}
      ${'project'}      | ${'project'}      | ${[getNamespacePolicyStorePolicies, mockNamespacePoliciesResponse()]}                | ${{ namespacePath: 'my-org/my-group/my-project' }}
    `(
      'on the $level list',
      ({ namespaceType, handlers: [policiesQuery, policiesResponse], provide }) => {
        const permissionsHandler = jest.fn();

        beforeEach(async () => {
          wrapper = shallowMount(App, {
            apolloProvider: createPolicyStoreMockApollo([
              [policiesQuery, jest.fn().mockResolvedValue(policiesResponse)],
              [
                getPolicyEvaluationsCount,
                jest.fn().mockResolvedValue(mockOrganizationEvaluationsCountResponse(0)),
              ],
              [getPolicyStoreNamespacePermissions, permissionsHandler],
            ]),
            provide: { organizationId: '1', namespaceType, ...provide },
          });
          await waitForPromises();
        });

        it('sends no permission read and passes the page-provided permission', () => {
          expect(permissionsHandler).not.toHaveBeenCalled();
          expect(findList().props('canCreatePolicy')).toBe(Boolean(provide.canCreatePolicy));
          expect(findList().props('loading')).toBe(false);
        });
      },
    );
  });

  // A project is read-only: it reads its own policyStore, authors nothing and
  // has no detail route for its rows.
  describe('project container', () => {
    const PROJECT_PATH = 'my-org/my-group/my-project';

    const createProjectComponent = ({
      handler = jest.fn().mockResolvedValue(mockNamespacePoliciesResponse()),
      evaluationsHandler = jest.fn(),
    } = {}) => {
      wrapper = shallowMount(App, {
        apolloProvider: createPolicyStoreMockApollo([
          [getNamespacePolicyStorePolicies, handler],
          [getPolicyEvaluationsCount, evaluationsHandler],
          [getNamespacePolicyEvaluationsCount, evaluationsHandler],
        ]),
        provide: {
          organizationId: '1',
          namespacePath: PROJECT_PATH,
          namespaceType: 'project',
        },
      });
    };

    it('fetches the project policies through its namespace by full path', async () => {
      const handler = jest.fn().mockResolvedValue(mockNamespacePoliciesResponse());

      createProjectComponent({ handler });
      await waitForPromises();

      expect(handler).toHaveBeenCalledWith({ fullPath: PROJECT_PATH, first: 20 });
      expect(findList().props('policies')).toEqual([mockListPolicy({ detailPath: '' })]);
      expect(findError().exists()).toBe(false);
    });

    // The project view provides neither path, so its rows link nowhere and the
    // create button never renders.
    it('offers no authoring controls and no detail path', async () => {
      createProjectComponent();
      await waitForPromises();

      expect(findList().props('policies')[0].detailPath).toBe('');
      expect(findList().props('newPolicyPath')).toBe('');
    });

    // The evaluations query is skipped from creation, so it never gets an
    // observer and its refetch() answers undefined rather than a promise.
    it('retries without touching the skipped evaluations query', async () => {
      const evaluationsHandler = jest.fn();

      createProjectComponent({
        handler: jest.fn().mockRejectedValue(new Error('network')),
        evaluationsHandler,
      });
      await waitForPromises();

      expect(findError().exists()).toBe(true);

      findError().vm.$emit('primary-action');
      await waitForPromises();

      expect(evaluationsHandler).not.toHaveBeenCalled();
      expect(findError().exists()).toBe(true);
    });

    // The field is empty for a project, so the stat is hidden rather than asked for.
    it('does not request the evaluations count and hides the stat', async () => {
      const evaluationsHandler = jest.fn();

      createProjectComponent({ evaluationsHandler });
      await waitForPromises();

      expect(evaluationsHandler).not.toHaveBeenCalled();
      expect(findList().props('showRecentEvaluations')).toBe(false);
    });

    it('reports a denied read the same way the other containers do', async () => {
      createProjectComponent({
        handler: jest.fn().mockResolvedValue(mockNamespaceInactiveStoreResponse()),
      });
      await waitForPromises();

      expect(findError().exists()).toBe(true);
      expect(findList().props('policies')).toEqual([]);
    });
  });
});
