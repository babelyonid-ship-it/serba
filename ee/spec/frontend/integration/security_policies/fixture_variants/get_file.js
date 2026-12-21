import { defineFixtureVariants, setFixtureData } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/get_file.query.graphql.json';

// `doesFileExist` reads presence from the length of `blobs.nodes` alone.
export default defineFixtureVariants({
  query: 'getFile',
  variants: {
    BASE: base,
    MISSING: setFixtureData(base, { path: 'project.repository.blobs.nodes' }, []),
  },
});
