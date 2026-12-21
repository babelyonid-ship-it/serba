import { print } from 'graphql/language/printer';
import buildReplicableItemQuery from 'ee/geo_replicable_item/graphql/replicable_item_query_builder';
import { MOCK_REPLICABLE_CLASS } from '../mock_data';

describe('buildReplicableItemQuery', () => {
  describe('query fields', () => {
    describe.each([true, false])('when verification=%s', (verificationEnabled) => {
      it('shows correct fields', () => {
        const query = buildReplicableItemQuery(
          MOCK_REPLICABLE_CLASS.graphqlRegistryIdType,
          MOCK_REPLICABLE_CLASS.graphqlFieldName,
          verificationEnabled,
        );
        expect(print(query)).toMatchSnapshot();
      });
    });
  });
});
