import { print } from 'graphql/language/printer';
import buildReplicableTypeQuery from 'ee/geo_replicable/graphql/replicable_type_query_builder';
import { MOCK_REPLICABLE_CLASS } from '../mock_data';

describe('buildReplicableTypeQuery', () => {
  describe('query fields', () => {
    describe.each([true, false])('when verification=%s', (verificationEnabled) => {
      it('shows correct fields', () => {
        const query = buildReplicableTypeQuery({
          graphqlFieldName: MOCK_REPLICABLE_CLASS.graphqlFieldName,
          graphqlRegistryIdType: MOCK_REPLICABLE_CLASS.graphqlRegistryIdType,
          verificationEnabled,
        });
        expect(print(query)).toMatchSnapshot();
      });
    });
  });
});
