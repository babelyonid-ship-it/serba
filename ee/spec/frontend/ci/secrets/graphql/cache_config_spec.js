import { createCache } from '~/lib/graphql';
import { SECRETS_CACHE_CONFIG } from 'ee/ci/secrets/graphql/cache_config';
import getStatusQuery from 'ee/ci/secrets/graphql/queries/get_project_secret_manager_status.query.graphql';
import getCountQuery from 'ee/ci/secrets/graphql/queries/get_ci_variables_secrets_migration_count.query.graphql';
import getScanStatusQuery from 'ee/ci/secrets/graphql/queries/get_ci_variables_secrets_migration_scan_status.query.graphql';
import { secretManagerStatusResponse } from '../mock_data';
import {
  mockCountResponse,
  mockScanStatusResponse,
} from '../components/ci_variables_migration/mock_data';

describe('SECRETS_CACHE_CONFIG', () => {
  const variables = { fullPath: 'path/to/project' };
  let cache;

  const writeScanStatus = () =>
    cache.writeQuery({
      query: getScanStatusQuery,
      variables,
      data: mockScanStatusResponse('SCANNING').data,
    });

  beforeEach(() => {
    cache = createCache(SECRETS_CACHE_CONFIG);
  });

  describe('when a migration query writes the same secrets manager', () => {
    const status = secretManagerStatusResponse('ACTIVE');

    beforeEach(() => {
      cache.writeQuery({ query: getStatusQuery, variables, data: status.data });
      writeScanStatus();
    });

    it('keeps the status', () => {
      expect(cache.readQuery({ query: getStatusQuery, variables })).toEqual(status.data);
    });
  });

  describe('when the scan status writes the same migration', () => {
    const count = mockCountResponse(3);
    const migration = (data) => data.secretsManager.ciVariablesSecretsMigration;

    beforeEach(() => {
      cache.writeQuery({ query: getCountQuery, variables, data: count.data });
      writeScanStatus();
    });

    it('keeps the count', () => {
      expect(migration(cache.readQuery({ query: getCountQuery, variables }))).toEqual({
        ...migration(count.data),
        scanStatus: 'SCANNING',
      });
    });
  });
});
