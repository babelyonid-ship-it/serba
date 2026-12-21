import createMockApollo, {
  createControlledMockApollo,
  createMockClient,
} from 'helpers/mock_apollo_helper';
import possibleTypes from '~/graphql_shared/possible_types.json';
import { typePolicies } from '~/lib/graphql';

// @gitlab/frontend-tests tests the helpers' behaviour.
describe('mock_apollo_helper wiring', () => {
  describe.each`
    name                            | getClient
    ${'createMockClient'}           | ${() => createMockClient()}
    ${'createMockApollo'}           | ${() => createMockApollo().clients.defaultClient}
    ${'createControlledMockApollo'} | ${() => createControlledMockApollo().apolloProvider.clients.defaultClient}
  `('$name', ({ getClient }) => {
    it('builds the cache with the monolith possibleTypes and typePolicies', () => {
      const { config } = getClient().cache;

      expect(config.possibleTypes).toEqual(possibleTypes);
      expect(config.typePolicies).toEqual(typePolicies);
    });
  });
});
