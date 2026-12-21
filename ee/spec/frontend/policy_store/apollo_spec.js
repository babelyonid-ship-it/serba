import { print, visit } from 'graphql';
import gql from 'graphql-tag';
import createDefaultClient, { createCache } from '~/lib/graphql';
import createApolloProvider, { addPolicyStoreTypePolicies } from 'ee/policy_store/apollo';
import getPolicyStorePolicies from 'ee/policy_store/graphql/get_policy_store_policies.query.graphql';
import getNamespacePolicyStorePolicies from 'ee/policy_store/graphql/get_namespace_policy_store_policies.query.graphql';
import getPolicyStoreCatalogs from 'ee/policy_store/graphql/get_policy_store_catalogs.query.graphql';
import {
  mockGraphqlPolicy,
  mockOrganizationPoliciesResponse,
  mockNamespacePoliciesResponse,
} from './mock_data';

// A second read of the namespace's policyStore. Inline, so this spec pins the
// Namespace merge without depending on which page document moves first. Apollo
// keys the field with its directives, so it must carry the same @gl_introduced.
// Keeps::CleanupGlIntroduced strips it from .graphql files only, so a spec below
// fails until it is dropped here too.
const namespaceCatalogsQuery = gql`
  query namespacePolicyStoreCatalogs($fullPath: ID!) {
    namespace(fullPath: $fullPath) {
      id
      policyStore @gl_introduced(version: "19.7.0") {
        triggers {
          id
          name
        }
        rules {
          id
          name
        }
        actions {
          id
          name
        }
        toolCallPresets {
          id
        }
      }
    }
  }
`;

const namespaceVariables = { fullPath: 'my-org/my-group' };
const policiesVariablesFor = (variables) => ({ ...variables, ids: [mockGraphqlPolicy().id] });

const containers = {
  organization: {
    container: 'organization',
    typename: 'Organization',
    policiesQuery: getPolicyStorePolicies,
    catalogsQuery: getPolicyStoreCatalogs,
    variables: { id: 'gid://gitlab/Organizations::Organization/1' },
    policiesData: mockOrganizationPoliciesResponse().data,
  },
  // namespace(fullPath) serves both a group and a project page.
  namespace: {
    container: 'namespace',
    typename: 'Namespace',
    policiesQuery: getNamespacePolicyStorePolicies,
    catalogsQuery: namespaceCatalogsQuery,
    variables: namespaceVariables,
    policiesData: mockNamespacePoliciesResponse().data,
  },
};

// Both documents select triggers, so the later write owns that field either way.
const catalogsFor = ({ policiesData, container }) => ({
  __typename: 'PolicyStore',
  triggers: policiesData[container].policyStore.triggers,
  rules: [{ __typename: 'PolicyStoreRule', id: 'custom', name: 'Custom' }],
  actions: [{ __typename: 'PolicyStoreAction', id: 'block', name: 'Block' }],
  toolCallPresets: [],
});

const catalogsDataFor = ({ policiesData, container }, policyStore) => ({
  [container]: { ...policiesData[container], policyStore },
});

const writePolicies = (cache, { policiesQuery, variables, policiesData }) =>
  cache.writeQuery({
    query: policiesQuery,
    variables: policiesVariablesFor(variables),
    data: policiesData,
  });

const writeCatalogs = (cache, setup, policyStore = catalogsFor(setup)) =>
  cache.writeQuery({
    query: setup.catalogsQuery,
    variables: setup.variables,
    data: catalogsDataFor(setup, policyStore),
  });

const readPolicies = (cache, { policiesQuery, variables }) =>
  cache.readQuery({ query: policiesQuery, variables: policiesVariablesFor(variables) });

const readCatalogs = (cache, { catalogsQuery, variables }) =>
  cache.readQuery({ query: catalogsQuery, variables });

const expectBothReadsKept = (cache, setup) => {
  expect(readPolicies(cache, setup)).toEqual(setup.policiesData);
  expect(readCatalogs(cache, setup)).toEqual(catalogsDataFor(setup, catalogsFor(setup)));
};

const policyStoreDirectives = (document) => {
  let directives;
  visit(document, {
    Field(node) {
      if (node.name.value === 'policyStore') {
        directives = node.directives.map((directive) => print(directive));
      }
    },
  });
  return directives;
};

const hostCacheWith = (cacheConfig) => {
  const cache = createCache(cacheConfig);
  addPolicyStoreTypePolicies(cache);
  return cache;
};

describe('policy store Apollo provider', () => {
  it('wraps the client it is given', () => {
    const client = createDefaultClient();

    // A boolean, because Jest hangs printing the diff of two Apollo clients.
    expect(createApolloProvider(client).defaultClient === client).toBe(true);
  });

  it('throws without a client instead of building its own', () => {
    expect(() => createApolloProvider()).toThrow(TypeError);
  });
});

describe('inline namespace catalogs query', () => {
  it('carries the same policyStore directives as the namespace policies document', () => {
    expect(policyStoreDirectives(namespaceCatalogsQuery)).toEqual(
      policyStoreDirectives(getNamespacePolicyStorePolicies),
    );
  });
});

// Every page runs several queries that all write the container's policyStore, which
// has no id of its own, so the cache has to merge those writes. The policy store's
// provider, built around a client with no cache config, and a host cache it
// registered on (an extracted app mounts on the host's client) must merge the same way.
describe.each`
  cacheName               | buildCache
  ${'the provider cache'} | ${() => createApolloProvider(createDefaultClient()).defaultClient.cache}
  ${'a host cache'}       | ${() => hostCacheWith()}
`('policyStore merge on $cacheName', ({ buildCache }) => {
  describe.each(Object.keys(containers))('for a %s', (name) => {
    const setup = containers[name];
    let cache;

    beforeEach(() => {
      cache = buildCache();
      writePolicies(cache, setup);
    });

    describe('when the catalogs read writes the same policyStore', () => {
      beforeEach(() => {
        writeCatalogs(cache, setup);
      });

      it('keeps both reads', () => {
        expectBothReadsKept(cache, setup);
      });
    });

    describe('when a later read of the same policyStore is denied', () => {
      beforeEach(() => {
        writeCatalogs(cache, setup, null);
      });

      it('keeps the policies read', () => {
        expect(readPolicies(cache, setup)).toEqual(setup.policiesData);
      });
    });
  });
});

describe('addPolicyStoreTypePolicies', () => {
  // Pins that the host cache alone does not merge, so the shared examples pass only
  // because of the registration. Apollo warns once per Type.field per module, and
  // no earlier example writes to an unregistered cache.
  describe.each(Object.keys(containers))('without registration, for a %s', (name) => {
    const setup = containers[name];

    it('loses the policies read on a host cache where it did not run', () => {
      const warnSpy = jest.spyOn(console, 'warn').mockImplementation();
      const cache = createCache();

      writePolicies(cache, setup);
      writeCatalogs(cache, setup);

      expect(readPolicies(cache, setup)).toBeNull();
      expect(warnSpy).toHaveBeenCalledWith(
        expect.stringContaining(
          `Cache data may be lost when replacing the policyStore field of a ${setup.typename} object`,
        ),
      );
    });
  });

  describe.each(Object.keys(containers))('for a %s', (name) => {
    const setup = containers[name];

    describe('when registered twice', () => {
      let cache;

      beforeEach(() => {
        cache = hostCacheWith();
        addPolicyStoreTypePolicies(cache);

        writePolicies(cache, setup);
        writeCatalogs(cache, setup);
      });

      it('gives the same result', () => {
        expectBothReadsKept(cache, setup);
      });
    });

    it('merges writes made after it ran on a cache that already holds a policyStore', () => {
      const cache = createCache();
      writePolicies(cache, setup);

      addPolicyStoreTypePolicies(cache);
      writeCatalogs(cache, setup);

      expectBothReadsKept(cache, setup);
    });
  });

  describe('on a host cache with its own Namespace policies', () => {
    const namespaceSetup = containers.namespace;
    const hostFieldQuery = gql`
      query hostNamespaceField($fullPath: ID!) {
        namespace(fullPath: $fullPath) {
          id
          hostField
        }
      }
    `;

    it('keeps the host policy on another Namespace field working', () => {
      const cache = hostCacheWith({
        typePolicies: { Namespace: { fields: { hostField: { read: () => 'from host policy' } } } },
      });

      writePolicies(cache, namespaceSetup);
      writeCatalogs(cache, namespaceSetup);

      expect(cache.readQuery({ query: hostFieldQuery, variables: namespaceVariables })).toEqual({
        namespace: {
          __typename: 'Namespace',
          id: namespaceSetup.policiesData.namespace.id,
          hostField: 'from host policy',
        },
      });
      expectBothReadsKept(cache, namespaceSetup);
    });

    it("replaces the host's own policyStore merge", () => {
      const cache = hostCacheWith({
        typePolicies: {
          Namespace: { fields: { policyStore: { merge: (existing, incoming) => incoming } } },
        },
      });

      writePolicies(cache, namespaceSetup);
      writeCatalogs(cache, namespaceSetup, null);

      expect(readPolicies(cache, namespaceSetup)).toEqual(namespaceSetup.policiesData);
    });
  });
});
