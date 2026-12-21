import {
  ciVariableSecretYaml,
  formatGraphQLError,
  hasSelectedTrialOrPaidAddOn,
  defaultSecretNames,
  isEnrollmentBlockedByEntitlement,
  migrationSelectionLimit,
  nextPollInterval,
  nextScanPollInterval,
  secretNameErrors,
  sortMigrationCandidates,
} from 'ee/ci/secrets/utils';
import { mockCandidate } from './components/ci_variables_migration/mock_data';

describe('ee/ci/secrets/utils', () => {
  describe('formatGraphQLError', () => {
    it('formats GraphQL errors', () => {
      expect(formatGraphQLError('GraphQL error: Permission denied')).toBe('Permission denied');
    });

    describe('when error is not a valid string', () => {
      it('returns a fallback error', () => {
        expect(formatGraphQLError([])).toBe(
          'An error occurred while fetching secrets manager data. Please try again.',
        );
      });
    });

    describe('when error string is empty', () => {
      it('uses a provided backup message', () => {
        expect(formatGraphQLError(undefined, 'Error message')).toBe('Error message');
      });
    });
  });

  describe('isEnrollmentBlockedByEntitlement', () => {
    it.each`
      entitlement                    | isEnrolled | isBlocked
      ${null}                        | ${false}   | ${false}
      ${null}                        | ${true}    | ${false}
      ${undefined}                   | ${false}   | ${false}
      ${{ state: 'TRIAL_ELIGIBLE' }} | ${false}   | ${false}
      ${{ state: 'TRIAL_ELIGIBLE' }} | ${true}    | ${false}
      ${{ state: 'TRIAL' }}          | ${false}   | ${false}
      ${{ state: 'TRIAL' }}          | ${true}    | ${false}
      ${{ state: 'PAID' }}           | ${false}   | ${false}
      ${{ state: 'PAID' }}           | ${true}    | ${false}
      ${{ state: 'OFFLINE_PAID' }}   | ${false}   | ${false}
      ${{ state: 'OFFLINE_PAID' }}   | ${true}    | ${false}
      ${{ state: 'BLOCKED' }}        | ${false}   | ${true}
      ${{ state: 'BLOCKED' }}        | ${true}    | ${false}
      ${{ state: 'INELIGIBLE' }}     | ${false}   | ${true}
      ${{ state: 'INELIGIBLE' }}     | ${true}    | ${false}
    `(
      'returns $isBlocked for entitlement $entitlement and isEnrolled $isEnrolled',
      ({ entitlement, isEnrolled, isBlocked }) => {
        expect(isEnrollmentBlockedByEntitlement(entitlement, isEnrolled)).toBe(isBlocked);
      },
    );
  });

  describe('hasSelectedTrialOrPaidAddOn', () => {
    it.each`
      entitlement                    | hasSelected
      ${null}                        | ${false}
      ${undefined}                   | ${false}
      ${{ state: 'TRIAL_ELIGIBLE' }} | ${false}
      ${{ state: 'INELIGIBLE' }}     | ${false}
      ${{ state: 'TRIAL' }}          | ${true}
      ${{ state: 'PAID' }}           | ${true}
      ${{ state: 'OFFLINE_PAID' }}   | ${true}
      ${{ state: 'BLOCKED' }}        | ${true}
    `('returns $hasSelected for entitlement $entitlement', ({ entitlement, hasSelected }) => {
      expect(hasSelectedTrialOrPaidAddOn(entitlement)).toBe(hasSelected);
    });
  });

  describe('migrationSelectionLimit', () => {
    it.each`
      remainingSecrets | limit
      ${null}          | ${1000}
      ${0}             | ${0}
      ${3}             | ${3}
      ${1000}          | ${1000}
      ${2000}          | ${1000}
    `('returns $limit for remainingSecrets $remainingSecrets', ({ remainingSecrets, limit }) => {
      expect(migrationSelectionLimit(remainingSecrets)).toBe(limit);
    });
  });

  describe('sortMigrationCandidates', () => {
    it('sorts by key, then by variable ID, oldest first', () => {
      const candidates = [
        mockCandidate({ id: 100, key: 'TOKEN' }),
        mockCandidate({ id: 9, key: 'TOKEN' }),
        mockCandidate({ id: 50, key: 'API_KEY' }),
      ];

      expect(
        sortMigrationCandidates(candidates).map(({ variable }) => [variable.key, variable.id]),
      ).toEqual([
        ['API_KEY', 'gid://gitlab/Ci::Variable/50'],
        ['TOKEN', 'gid://gitlab/Ci::Variable/9'],
        ['TOKEN', 'gid://gitlab/Ci::Variable/100'],
      ]);
    });
  });

  describe('defaultSecretNames', () => {
    const namesOf = (candidates) => Object.values(defaultSecretNames(candidates));

    it('gives the oldest variable the key and later ones the lowest free suffix', () => {
      const candidates = [
        mockCandidate({ id: 30, key: 'TOKEN' }),
        mockCandidate({ id: 10, key: 'TOKEN' }),
        mockCandidate({ id: 20, key: 'TOKEN' }),
      ];

      expect(defaultSecretNames(candidates)).toEqual({
        'gid://gitlab/Ci::Variable/10': 'TOKEN',
        'gid://gitlab/Ci::Variable/20': 'TOKEN_2',
        'gid://gitlab/Ci::Variable/30': 'TOKEN_3',
      });
    });

    it('skips a suffix that another selected variable has as its key', () => {
      const candidates = [
        mockCandidate({ id: 1, key: 'TOKEN' }),
        mockCandidate({ id: 2, key: 'TOKEN' }),
        mockCandidate({ id: 3, key: 'TOKEN_2' }),
      ];

      expect(namesOf(candidates)).toEqual(['TOKEN', 'TOKEN_3', 'TOKEN_2']);
    });

    it('keeps a key that an older variable did not take', () => {
      const candidates = [
        mockCandidate({ id: 1, key: 'TOKEN_2' }),
        mockCandidate({ id: 2, key: 'TOKEN' }),
        mockCandidate({ id: 3, key: 'TOKEN' }),
      ];

      expect(namesOf(candidates)).toEqual(['TOKEN_2', 'TOKEN', 'TOKEN_3']);
    });

    it('skips a suffix that an unselected candidate has as its key', () => {
      const selected = [
        mockCandidate({ id: 1, key: 'TOKEN' }),
        mockCandidate({ id: 2, key: 'TOKEN' }),
      ];
      const candidates = [...selected, mockCandidate({ id: 3, key: 'TOKEN_2' })];

      expect(Object.values(defaultSecretNames(selected, candidates))).toEqual(['TOKEN', 'TOKEN_3']);
    });

    it('shortens a long key so the suffixed name stays within the name limit', () => {
      const key = 'A'.repeat(255);
      const candidates = [mockCandidate({ id: 1, key }), mockCandidate({ id: 2, key })];

      expect(namesOf(candidates)).toEqual([key, `${'A'.repeat(253)}_2`]);
    });
  });

  describe('secretNameErrors', () => {
    const rows = (...names) => names.map((name, index) => ({ id: index, name }));
    const duplicateMessage = 'Another secret in this list has this name.';

    it.each`
      names                      | errors
      ${['API_KEY', 'TOKEN']}    | ${{}}
      ${['  ', 'TOKEN']}         | ${{ 0: { message: 'Enter a secret name.' } }}
      ${['API-KEY', 'TOKEN']}    | ${{ 0: { message: 'Use only letters, digits, and underscores.' } }}
      ${['A'.repeat(256)]}       | ${{ 0: { message: 'The name must be 255 characters or fewer.' } }}
      ${['TOKEN', ' TOKEN ']}    | ${{ 1: { message: duplicateMessage } }}
      ${['TOKEN', 'A', 'TOKEN']} | ${{ 2: { message: duplicateMessage } }}
    `('returns $errors for $names', ({ names, errors }) => {
      expect(secretNameErrors(rows(...names))).toEqual(errors);
    });
  });

  describe('nextPollInterval', () => {
    it.each`
      interval | hasChanged | expected
      ${null}  | ${false}   | ${2000}
      ${8000}  | ${true}    | ${2000}
      ${8000}  | ${false}   | ${16000}
      ${16000} | ${false}   | ${30000}
      ${30000} | ${false}   | ${30000}
    `(
      'returns $expected after $interval for hasChanged $hasChanged',
      ({ interval, hasChanged, expected }) => {
        expect(nextPollInterval(interval, hasChanged)).toBe(expected);
      },
    );
  });

  describe('nextScanPollInterval', () => {
    it.each`
      interval     | expected
      ${null}      | ${500}
      ${undefined} | ${500}
      ${0}         | ${500}
      ${500}       | ${1000}
      ${1000}      | ${2000}
      ${2000}      | ${4000}
      ${4000}      | ${8000}
      ${8000}      | ${8000}
      ${6000}      | ${8000}
    `('returns $expected after $interval', ({ interval, expected }) => {
      expect(nextScanPollInterval(interval)).toBe(expected);
    });
  });

  describe('ciVariableSecretYaml', () => {
    const snippet = (variableType) =>
      ciVariableSecretYaml({ variableKey: 'API_KEY', variableType, secretName: 'API_KEY_2' });

    it('reads the secret into the variable key and keeps an ENV_VAR variable a plain value', () => {
      expect(snippet('ENV_VAR')).toBe(
        [
          'secrets:',
          '  API_KEY:',
          '    gitlab_secrets_manager:',
          '      name: API_KEY_2',
          '    file: false',
        ].join('\n'),
      );
    });

    it('keeps a FILE variable a file', () => {
      expect(snippet('FILE')).not.toContain('file:');
    });
  });
});
