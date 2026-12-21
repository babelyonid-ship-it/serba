import { GL_COLOR_BLUE_100 } from '@gitlab/ui/src/tokens/build/js/tokens';
import { __, s__ } from '~/locale';
import { helpPagePath } from '~/helpers/help_page_helper';

export const SECRET_DESCRIPTION_MAX_LENGTH = 200;
// mirrors SECRET_NAME_FORMAT and the name length limit in ee/app/models/secrets_management/base_secret.rb
export const SECRET_NAME_MAX_LENGTH = 255;
export const SECRET_NAME_REGEX = /^[a-zA-Z0-9_]+$/;
export const BRANCH_QUERY_LIMIT = 100;
export const PROJECT_SECRETS_QUERY_LIMIT = 100;
export const GROUP_SECRETS_QUERY_LIMIT = 500;

export const ALL_BRANCHES_OPTION = {
  value: '*',
  text: '*',
};

export const ALL_BRANCHES_TOGGLE_TEXT = __('All (default)');

export const INDEX_ROUTE_NAME = 'index';
export const NEW_ROUTE_NAME = 'new';
export const DETAILS_ROUTE_NAME = 'details';
export const EDIT_ROUTE_NAME = 'edit';
export const IMPORT_VARIABLES_ROUTE_NAME = 'import-variables';

export const SCOPED_LABEL_COLOR = GL_COLOR_BLUE_100;

// contexts the secrets manager page works in
export const ENTITY_GROUP = 'group';
export const ENTITY_PROJECT = 'project';
export const ACCEPTED_CONTEXTS = [ENTITY_GROUP, ENTITY_PROJECT];

export const SECRET_MANAGER_STATUS_ACTIVE = 'ACTIVE';
export const SECRET_MANAGER_STATUS_INACTIVE = 'INACTIVE';
export const SECRET_MANAGER_STATUS_PROVISIONING = 'PROVISIONING';
export const SECRET_MANAGER_STATUS_DEPROVISIONING = 'DEPROVISIONING';
export const SECRET_MANAGER_STATUS_ERROR = 'ERROR'; // when we fail to fetch the status

// The backend rejects updates to stale secrets; in-progress states are left out as they are transient.
export const SECRET_STALE_STATUSES = ['CREATE_STALE', 'UPDATE_STALE'];

export const SECRET_STATUS_ICONS_OPTICALLY_ALIGNED = [
  'COMPLETED',
  'CREATE_IN_PROGRESS',
  'UPDATE_IN_PROGRESS',
];

export const SECRET_STATUS = {
  COMPLETED: {
    icon: 'status-success',
    iconSize: 'sm',
    variant: 'success',
    text: __('Healthy'),
    description: s__('SecretsManager|Secret created or updated successfully.'),
  },
  CREATE_IN_PROGRESS: {
    icon: 'status-running',
    iconSize: 'sm',
    variant: 'neutral',
    text: __('Creating'),
    description: s__('SecretsManager|Secret is being created.'),
  },
  CREATE_STALE: {
    icon: 'warning-solid',
    iconSize: 'sm',
    variant: 'danger',
    text: __('Needs attention'),
    description: s__('SecretsManager|Secret creation failed. Delete the secret and try again.'),
  },
  UPDATE_IN_PROGRESS: {
    icon: 'status-running',
    iconSize: 'sm',
    variant: 'neutral',
    text: __('Updating'),
    description: s__('SecretsManager|Secret is being updated.'),
  },
  UPDATE_STALE: {
    icon: 'warning-solid',
    iconSize: 'sm',
    variant: 'danger',
    text: __('Needs attention'),
    description: s__('SecretsManager|Secret update failed. Delete the secret and try again.'),
  },
};

export const SECRET_ROTATION_STATUS = {
  approaching: 'APPROACHING',
  overdue: 'OVERDUE',
};

export const POLL_INTERVAL = 2000;

// event tracking
export const GROUP_EVENTS = {
  pageVisit: 'visit_group_secrets_manager',
};

export const PROJECT_EVENTS = {
  pageVisit: 'visit_project_secrets_manager',
};

export const PAGE_VISIT_EDIT = 'edit_form';
export const PAGE_VISIT_NEW = 'create_form';
export const PAGE_VISIT_SECRET_DETAILS = 'secret_details_page';
export const PAGE_VISIT_SECRETS_TABLE = 'secrets_table_page';

export const I18N_OPEN_BETA_ALERT = {
  title: s__('SecretsManager|Charges may be incurred at the end of open beta'),
  description: s__(
    'SecretsManager|GitLab Secrets Manager is free during open beta, but will consume %{linkStart}GitLab Credits%{linkEnd} when it becomes generally available. Credits will be consumed only if you opt in. You will receive advance notice before general availability.',
  ),
};

export const SECRETS_MANAGER_BILLING_DOCS_LINK = helpPagePath(
  'ci/secrets/secrets_manager/credit_usage',
);
export const CONFIGURE_OPENBAO_DOCS_LINK = helpPagePath('administration/secrets_manager/_index');
export const TROUBLESHOOT_OPENBAO_DOCS_LINK = helpPagePath(
  'administration/secrets_manager/troubleshooting',
);
export const SECRETS_MANAGER_PAID_ALERT = {
  description: s__(
    'SecretsManager|GitLab Secrets Manager consumes GitLab Credits when storing new secrets or fetching secrets.',
  ),
  disabledDescription: s__(
    'SecretsManager|Project and group members can only view details or delete existing secrets. When enabled, GitLab Secrets Manager consumes GitLab Credits.',
  ),
  linkText: s__('SecretsManager|How does GitLab Secrets Manager use GitLab Credits?'),
  link: SECRETS_MANAGER_BILLING_DOCS_LINK,
};

// Entitlement states — mirrors SecretsManagement::Entitlement::STATES
export const ENTITLEMENT_STATE_TRIAL_ELIGIBLE = 'TRIAL_ELIGIBLE';
export const ENTITLEMENT_STATE_TRIAL = 'TRIAL';
export const ENTITLEMENT_STATE_PAID = 'PAID';
export const ENTITLEMENT_STATE_OFFLINE_PAID = 'OFFLINE_PAID';
export const ENTITLEMENT_STATE_BLOCKED = 'BLOCKED';
export const ENTITLEMENT_STATE_INELIGIBLE = 'INELIGIBLE';

// Blocked reasons — mirrors SecretsManagement::Entitlement::BLOCKED_REASONS
export const BLOCKED_REASON_CREDITS_EXHAUSTED = 'CREDITS_EXHAUSTED';
export const BLOCKED_REASON_GRACE = 'GRACE';
export const BLOCKED_REASON_ON_DEMAND_DISABLED = 'ON_DEMAND_DISABLED';
export const BLOCKED_REASON_SUBSCRIPTION_GRACE_PERIOD_EXPIRED = 'SUBSCRIPTION_GRACE_PERIOD_EXPIRED';
export const BLOCKED_REASON_TRIAL_EXPIRED = 'TRIAL_EXPIRED';

export const I18N_TRIAL_ALERT = {
  descriptionNoOnDemand: s__(
    'SecretsManagerTrial|Contact your subscription owner to enable on-demand billing and avoid disruption.',
  ),
  descriptionOfflineLicense: s__(
    'SecretsManagerTrial|Contact your subscription owner to update your license so it includes GitLab Secrets Manager.',
  ),
  descriptionOnDemandEnabled: s__(
    'SecretsManagerTrial|When all trial credits are used up, GitLab Secrets Manager starts using GitLab Credits. %{linkStart}How does GitLab Secrets Manager use GitLab Credits?%{linkEnd}',
  ),
  descriptionOnDemandDisabled: s__(
    'SecretsManagerTrial|Contact your subscription owner to purchase a Monthly Commitment of GitLab Credits or accept on-demand billing and avoid a service disruption. %{linkStart}How does GitLab Secrets Manager use GitLab Credits?%{linkEnd}',
  ),
};

// The trial ran out of credits or time without on-demand billing, so the
// namespace is read-only until the owner buys credits or accepts on-demand.
const TRIAL_ALERT_OPTIONS_TRIAL_ENDED = {
  variant: 'danger',
  title: s__('SecretsManagerTrial|Your GitLab Secrets Manager trial has ended'),
  description: s__(
    'SecretsManagerTrial|You can only view details or delete existing secrets. Please visit the %{portalLinkStart}Customer Portal%{portalLinkEnd} or contact your subscription owner to purchase a Monthly Commitment of GitLab Credits or accept on-demand billing.',
  ),
};

export const TRIAL_ALERT_OPTIONS_BLOCKED = {
  [BLOCKED_REASON_CREDITS_EXHAUSTED]: TRIAL_ALERT_OPTIONS_TRIAL_ENDED,
  [BLOCKED_REASON_GRACE]: {
    variant: 'danger',
    title: s__('SecretsManagerTrial|Your secrets manager subscription has been cancelled'),
    description: s__(
      'SecretsManagerTrial|You have a short grace period remaining before access is removed. Contact your subscription owner to enable on-demand billing and avoid disruption.',
    ),
  },
  [BLOCKED_REASON_ON_DEMAND_DISABLED]: {
    variant: 'danger',
    title: s__('SecretsManagerTrial|On-demand billing is disabled'),
    description: I18N_TRIAL_ALERT.descriptionNoOnDemand,
  },
  [BLOCKED_REASON_SUBSCRIPTION_GRACE_PERIOD_EXPIRED]: {
    variant: 'danger',
    title: s__(
      'SecretsManagerTrial|Your secrets manager add-on has been removed from your license',
    ),
    description: I18N_TRIAL_ALERT.descriptionNoOnDemand,
  },
  [BLOCKED_REASON_TRIAL_EXPIRED]: TRIAL_ALERT_OPTIONS_TRIAL_ENDED,
};

export const WRITE_DENIAL_REASON_TRIAL_REQUIRED = 'TRIAL_REQUIRED';
export const WRITE_DENIAL_REASON_INELIGIBLE = 'INELIGIBLE';

export const TRIAL_ALERT_OPTIONS_INELIGIBLE = {
  variant: 'warning',
  title: s__('SecretsManagerTrial|GitLab Secrets Manager is unavailable'),
  description: s__(
    'SecretsManagerTrial|GitLab could not confirm that your subscription includes GitLab Secrets Manager. Contact your subscription owner.',
  ),
};

export const TRIAL_ALERT_OPTIONS_TRIAL_REQUIRED = {
  variant: 'danger',
  title: s__('SecretsManagerTrial|GitLab Secrets Manager is disabled'),
  description: s__(
    'SecretsManagerTrial|Secrets are read-only until GitLab Secrets Manager is enabled. Contact your group owner or instance administrator to start a trial or enable with GitLab Credits.',
  ),
};

export const TRIAL_CREDITS_LOW_PERCENTAGE = 10;

// Absolute cutoff at which the free-beta program ends for SaaS.
// Displayed on the beta transition alert and used to compute a
// countdown. Once the backend reports the beta program ended,
// the alert flips to the danger variant and this value is no longer read.
// Cutoff date: September 21, 2026 at 12:00 AM (midnight) PDT.
export const BETA_CUTOFF_DATE = '2026-09-21T00:00:00-07:00';

// When TLG starts a trial, we chain three mutations: enrollment, trial,
// provisioning. Backend returning these error strings should be treated
// as a success in the trial-button-chain so a retry on partial progress
// no-ops instead of surfacing a misleading error.
// Matched literally against server response text -- not user-facing copy.
/* eslint-disable @gitlab/require-i18n-strings */
export const BENIGN_ENROLL_ERRORS = ['Namespace is already enrolled.'];
export const BENIGN_TRIAL_ERRORS = ['A Secrets Manager trial is already active for this group.'];
export const BENIGN_PROVISION_ERRORS = ['Secrets manager already initialized for the group.'];
/* eslint-enable @gitlab/require-i18n-strings */

export const I18N_TRIAL_STARTED_ALERT = s__(
  'SecretsManager|The GitLab Secrets Manager trial has been enabled for all groups and projects within this namespace. %{linkStart}Manage group permissions.%{linkEnd}',
);

export const I18N_SETUP_IN_PROGRESS = s__(
  'SecretsManager|Do not close this page until Secrets Manager is finished setting up.',
);

export const I18N_ADD_ON_ENABLED_ALERT = s__(
  'SecretsManager|The GitLab Secrets Manager has been enabled for all groups and projects in this namespace. %{linkStart}Manage group permissions.%{linkEnd}',
);

export const I18N_SECRETS_EMPTY_STATE = {
  title: s__('SecretsManager|Secure your sensitive information'),
  description: s__(
    'SecretsManager|Use the secrets manager to store your sensitive credentials, and then safely use them in your processes.',
  ),
  groupSubheader: s__(
    'SecretsManager|By default, all subgroups and projects can use stored secrets in their pipelines.',
  ),
};

// CI/CD variable migration
export const MIGRATION_STEP_SELECT = 1;
export const MIGRATION_STEP_REVIEW = 2;
export const MIGRATION_STEP_CREATE = 3;
export const MIGRATION_REASON_HIDDEN = 'HIDDEN';
export const MIGRATION_REASON_MASKED = 'MASKED';
export const MIGRATION_REASON_SECRET_DETECTION_RULE = 'SECRET_DETECTION_RULE';
export const MIGRATION_SCAN_STATUS_SCANNING = 'SCANNING';
export const MIGRATION_SCAN_STATUS_FAILED = 'FAILED';
// Longer than the scan's own 90-second limit, to leave time for the job to be picked up.
export const MIGRATION_SCAN_POLL_DURATION = 120000;
// The user waits on the scan, so the checks start fast and cap low.
export const MIGRATION_SCAN_POLL_INITIAL_INTERVAL = 500;
export const MIGRATION_SCAN_POLL_MAX_INTERVAL = 8000;
export const MIGRATION_RUN_STATE_RUNNING = 'RUNNING';
export const MIGRATION_RUN_STATE_INTERRUPTED = 'INTERRUPTED';
export const MIGRATION_RUN_FINISHED_TITLE = s__(
  'SecretsManagerMigration|Finished creating secrets from your CI/CD variables',
);
export const MIGRATION_RUN_STOPPED_TITLE = s__(
  'SecretsManagerMigration|Stopped creating secrets from your CI/CD variables',
);
export const MIGRATION_ITEM_STATE_CREATED = 'CREATED';
export const MIGRATION_ITEM_STATE_FAILED = 'FAILED';
export const MIGRATION_POLL_MAX_INTERVAL = 30000;
export const MIGRATION_LIST_REFRESH_INTERVAL = 10000;
// The start mutation's limit, `Types::BaseArgument::MAX_ARRAY_SIZE`.
export const MIGRATION_MAX_VARIABLES = 1000;
// Pages of 100 candidates, so the page lists as many as one import can take.
export const MIGRATION_CANDIDATES_MAX_PAGES = 10;
export const CI_VARIABLE_TYPE_ENV_VAR = 'ENV_VAR';

const MIGRATION_SUBSCRIPTION_MESSAGE = s__(
  "SecretsManagerMigration|Your subscription doesn't allow creating secrets in GitLab Secrets Manager. Contact your subscription owner or billing administrator.",
);
export const MIGRATION_ACCESS_LOST = 'ACCESS_LOST';
export const MIGRATION_START_ERROR_MESSAGES = {
  RUN_IN_PROGRESS: s__(
    'SecretsManagerMigration|Another import is already running in this project. Wait for it to finish before you start a new one.',
  ),
  INVALID_VARIABLES: s__(
    'SecretsManagerMigration|Some selected variables changed or were deleted. Reload the page and select the variables again.',
  ),
  INVALID_ITEMS: s__(
    "SecretsManagerMigration|This secret can't be retried because it was deleted or didn't fail. Reload the page and try again.",
  ),
  INVALID_SECRET_NAMES: s__(
    "SecretsManagerMigration|Some secret names aren't valid or already belong to a secret in GitLab Secrets Manager. Rename them and try again.",
  ),
  SECRETS_LIMIT_EXCEEDED: s__(
    "SecretsManagerMigration|This project can't store that many more secrets. Select fewer variables.",
  ),
  [MIGRATION_ACCESS_LOST]: s__(
    "SecretsManagerMigration|You don't have permission to manage CI/CD variables and create secrets in this project. Ask a project owner for access.",
  ),
  PROJECT_INACTIVE: s__(
    "SecretsManagerMigration|You can't import CI/CD variables because this project is archived or scheduled for deletion.",
  ),
  SECRETS_MANAGER_INACTIVE: s__(
    "SecretsManagerMigration|You can't import CI/CD variables because GitLab Secrets Manager isn't active in this project.",
  ),
  ENTITLEMENT_BLOCKED: MIGRATION_SUBSCRIPTION_MESSAGE,
};
export const MIGRATION_RUN_STOPPED_MESSAGE = s__(
  'SecretsManagerMigration|Secret creation has stopped. The secrets already created are stored in GitLab Secrets Manager. To create the rest, import the variables again.',
);
export const MIGRATION_RUN_CREATED_SUMMARY = s__(
  'SecretsManagerMigration|%{created} of %{total} created',
);
// A retry has nothing to select, so these denials ask for another action.
export const MIGRATION_RETRY_ERROR_MESSAGES = {
  SECRETS_LIMIT_EXCEEDED: s__(
    "SecretsManagerMigration|This project has reached its secrets limit. Delete secrets you don't need, then retry.",
  ),
};
export const MIGRATION_START_FAILED_MESSAGE = s__(
  'SecretsManagerMigration|Could not start the import. Reload the page and try again.',
);
