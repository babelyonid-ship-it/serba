import { s__, sprintf } from '~/locale';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import {
  CI_VARIABLE_TYPE_ENV_VAR,
  ENTITLEMENT_STATE_BLOCKED,
  ENTITLEMENT_STATE_INELIGIBLE,
  ENTITLEMENT_STATE_TRIAL_ELIGIBLE,
  MIGRATION_MAX_VARIABLES,
  MIGRATION_POLL_MAX_INTERVAL,
  MIGRATION_SCAN_POLL_INITIAL_INTERVAL,
  MIGRATION_SCAN_POLL_MAX_INTERVAL,
  POLL_INTERVAL,
  SECRET_NAME_MAX_LENGTH,
  SECRET_NAME_REGEX,
} from './constants';

// An enrolled namespace can always unenroll: unenrolling doesn't check the entitlement, and
// INELIGIBLE is also what a failed CustomersDot lookup resolves to.
export const isEnrollmentBlockedByEntitlement = (entitlement, isEnrolled) =>
  [ENTITLEMENT_STATE_BLOCKED, ENTITLEMENT_STATE_INELIGIBLE].includes(entitlement?.state) &&
  !isEnrolled;

// A namespace has picked a trial or paid add-on once its entitlement moves past
// `trial_eligible`; `blocked` counts because it can only follow a trial or a
// subscription that lapsed. Nothing has been selected while the entitlement is
// unresolved, `trial_eligible`, or `ineligible`.
export const hasSelectedTrialOrPaidAddOn = (entitlement) =>
  Boolean(entitlement) &&
  entitlement.state !== ENTITLEMENT_STATE_TRIAL_ELIGIBLE &&
  entitlement.state !== ENTITLEMENT_STATE_INELIGIBLE;

export const formatGraphQLError = (errorString, defaultMessage) => {
  if (typeof errorString === 'string' && errorString.length > 0) {
    return errorString.replace('GraphQL error: ', '');
  }

  return (
    defaultMessage ||
    s__('SecretsManager|An error occurred while fetching secrets manager data. Please try again.')
  );
};

const variableNumericId = (candidate) => getIdFromGraphQLId(candidate.variable.id);

const compareStrings = (a, b) => {
  if (a === b) return 0;
  return a < b ? -1 : 1;
};

// The API returns candidates newest first; the steps list them by key, oldest first.
export const sortMigrationCandidates = (candidates) =>
  [...candidates].sort(
    (a, b) =>
      compareStrings(a.variable.key, b.variable.key) || variableNumericId(a) - variableNumericId(b),
  );

// How many variables an import can take: `remainingSecrets` is null when the project has no
// secrets limit, and the start mutation takes at most MIGRATION_MAX_VARIABLES.
export const migrationSelectionLimit = (remainingSecrets) =>
  Math.min(remainingSecrets ?? Infinity, MIGRATION_MAX_VARIABLES);

// The oldest variable with a key keeps it as its secret name. Later ones get the lowest free
// KEY_N, skipping the keys of all candidates, so an unselected variable can still keep its key.
export const defaultSecretNames = (candidates, allCandidates = candidates) => {
  const keys = new Set(allCandidates.map(({ variable }) => variable.key));
  const taken = new Set();
  const suffixedName = (key, suffix) => {
    const end = `_${suffix}`;
    return `${key.slice(0, SECRET_NAME_MAX_LENGTH - end.length)}${end}`;
  };
  const freeName = (key) => {
    if (!taken.has(key)) return key;

    let suffix = 2;
    while (taken.has(suffixedName(key, suffix)) || keys.has(suffixedName(key, suffix))) {
      suffix += 1;
    }
    return suffixedName(key, suffix);
  };

  return Object.fromEntries(
    [...candidates]
      .sort((a, b) => variableNumericId(a) - variableNumericId(b))
      .map(({ variable: { id, key } }) => {
        const name = freeName(key);
        taken.add(name);
        return [id, name];
      }),
  );
};

// Rows in display order: only a name's later uses count as duplicates.
export const secretNameErrors = (rows) => {
  const names = rows.map(({ name }) => name.trim());

  return rows.reduce((errors, { id }, index) => {
    const name = names[index];
    let error = null;

    if (!name) {
      error = { message: s__('SecretsManagerMigration|Enter a secret name.') };
    } else if (!SECRET_NAME_REGEX.test(name)) {
      error = {
        message: s__('SecretsManagerMigration|Use only letters, digits, and underscores.'),
      };
    } else if (name.length > SECRET_NAME_MAX_LENGTH) {
      error = {
        message: sprintf(s__('SecretsManager|The name must be %{max} characters or fewer.'), {
          max: SECRET_NAME_MAX_LENGTH,
        }),
      };
    } else if (names.indexOf(name) !== index) {
      error = {
        message: s__('SecretsManagerMigration|Another secret in this list has this name.'),
      };
    }

    return error ? { ...errors, [id]: error } : errors;
  }, {});
};

// Polls fast at first and after a change, and backs off while nothing changes.
export const nextPollInterval = (interval, hasChanged) =>
  !interval || hasChanged ? POLL_INTERVAL : Math.min(interval * 2, MIGRATION_POLL_MAX_INTERVAL);

export const nextScanPollInterval = (interval) =>
  !interval
    ? MIGRATION_SCAN_POLL_INITIAL_INTERVAL
    : Math.min(interval * 2, MIGRATION_SCAN_POLL_MAX_INTERVAL);

/* eslint-disable @gitlab/require-i18n-strings -- CI/CD YAML syntax, not UI text */
// Jobs get secrets as files by default; `file: false` keeps an ENV_VAR variable a plain value.
export const ciVariableSecretYaml = ({ variableKey, variableType, secretName }) =>
  [
    'secrets:',
    `  ${variableKey}:`,
    '    gitlab_secrets_manager:',
    `      name: ${secretName}`,
    ...(variableType === CI_VARIABLE_TYPE_ENV_VAR ? ['    file: false'] : []),
  ].join('\n');
/* eslint-enable @gitlab/require-i18n-strings */
