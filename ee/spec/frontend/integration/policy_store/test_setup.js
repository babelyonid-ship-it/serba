import { NAMESPACE_TYPE_GROUP, NAMESPACE_TYPE_ORGANIZATION } from 'ee/policy_store/constants';
import groupPolicy from 'test_fixtures/graphql/policy_store/integration/by_request/group_policy.query.graphql.json';
import organizationPolicy from 'test_fixtures/graphql/policy_store/integration/by_request/organization_policy.query.graphql.json';
import initPolicyStoreDetail from 'ee/policy_store/init_detail';
import initPolicyStoreEditor from 'ee/policy_store/init_editor';
import initPolicyStoreList from 'ee/policy_store/init_list';
import { registerBootstrappedApp, setWindowLocation } from './test_support/harness';
import { getText, waitForAssertion } from './test_support/dom_helpers';
import { GROUP_PATH, ORGANIZATION_ID, PROJECT_PATH } from './test_constants';

export { GROUP_PATH, ORGANIZATION_ID, PROJECT_PATH };

const EMPTY_LIST_SVG_PATH = '/assets/illustrations/empty-state/empty-secure-add-md.svg';

const GROUP_LIST_PATH = `/groups/${GROUP_PATH}/-/security/policy_store`;
const ORGANIZATION_LIST_PATH = `/o/flightjs/-/security/policy_store`;

// Hand-copied from ee/app/views/{groups,projects,organizations}/security/policy_store/index.html.haml.
const LIST_DATASETS = {
  [GROUP_PATH]: {
    namespacePath: GROUP_PATH,
    namespaceType: 'group',
    organizationId: ORGANIZATION_ID,
    emptyListSvgPath: EMPTY_LIST_SVG_PATH,
    newPolicyPath: `${GROUP_LIST_PATH}/new`,
    listPath: GROUP_LIST_PATH,
  },
  // Read-only: the view sets no create, new or list path.
  [PROJECT_PATH]: {
    namespacePath: PROJECT_PATH,
    namespaceType: 'project',
    organizationId: ORGANIZATION_ID,
    emptyListSvgPath: EMPTY_LIST_SVG_PATH,
  },
};

const ORGANIZATION_DATASET = {
  organizationId: ORGANIZATION_ID,
  namespaceType: 'organization',
  emptyListSvgPath: EMPTY_LIST_SVG_PATH,
  canCreatePolicy: 'true',
  newPolicyPath: `${ORGANIZATION_LIST_PATH}/new`,
  listPath: ORGANIZATION_LIST_PATH,
};

const LIST_LOCATIONS = {
  [GROUP_PATH]: GROUP_LIST_PATH,
  [PROJECT_PATH]: `/${PROJECT_PATH}/-/security/policy_store`,
};

const listPageFor = ({ fullPath, organizationId }) => {
  if (organizationId) {
    return {
      dataset: { ...ORGANIZATION_DATASET, organizationId },
      location: ORGANIZATION_LIST_PATH,
    };
  }

  if (!LIST_DATASETS[fullPath]) {
    throw new Error(
      `No policy store list for "${fullPath}". Mount ${GROUP_PATH}, ${PROJECT_PATH} or an organization id.`,
    );
  }

  return { dataset: LIST_DATASETS[fullPath], location: LIST_LOCATIONS[fullPath] };
};

/**
 * Mounts the policy store list page of a group, a project or an organization.
 *
 * @param {Object} resource
 * @param {string} [resource.fullPath] - GROUP_PATH or PROJECT_PATH.
 * @param {string} [resource.organizationId] - The organization, instead of a path.
 */
export function mountPolicyStoreList(resource) {
  const { dataset, location } = listPageFor(resource);

  setWindowLocation(location);

  const el = document.createElement('div');
  el.id = 'js-policy-store';
  Object.assign(el.dataset, dataset);
  document.body.appendChild(el);

  return registerBootstrappedApp(initPolicyStoreList(el));
}

// GlTable renders its empty state inside a `b-table-empty-row`, which is not a policy.
const findPolicyRows = () => [
  ...document.querySelectorAll('tbody tr:not(.b-table-empty-row):not(.b-table-details)'),
];

const findPolicyNames = () => findPolicyRows().map((row) => getText(row.querySelector('td')));

export const expectListToShow = (names) =>
  waitForAssertion(() => {
    expect(findPolicyNames()).toEqual(names);
  });

const [recordedGroupPolicy] = groupPolicy.data.namespace.policyStore.policies.nodes;
const [recordedOrganizationPolicy] =
  organizationPolicy.data.organization.policyStore.policies.nodes;

export const GROUP_POLICY_ID = String(recordedGroupPolicy.id);
export const ORGANIZATION_POLICY_ID = String(recordedOrganizationPolicy.id);
export const RECORDED_GROUP_NAME = recordedGroupPolicy.group.name;
// The detail page writes only the policies whose group path is its own, so its group is the recorded one.
export const RECORDED_GROUP_PATH = recordedGroupPolicy.group.fullPath;

const RECORDED_GROUP_LIST_PATH = `/groups/${RECORDED_GROUP_PATH}/-/security/policy_store`;

// Hand-copied from ee/app/views/{groups,organizations}/security/policy_store/show.html.haml.
const detailPageFor = ({ fullPath, organizationId, policyId }) => {
  if (organizationId) {
    return {
      dataset: {
        organizationId,
        namespaceType: 'organization',
        policyId,
        canUpdatePolicy: 'true',
        canDeletePolicy: 'true',
        listPath: ORGANIZATION_LIST_PATH,
        editPath: `${ORGANIZATION_LIST_PATH}/${policyId}/edit`,
      },
      location: `${ORGANIZATION_LIST_PATH}/${policyId}`,
    };
  }

  if (fullPath !== RECORDED_GROUP_PATH) {
    throw new Error(
      `No policy store detail page for "${fullPath}". Mount RECORDED_GROUP_PATH or an organization id.`,
    );
  }

  return {
    dataset: {
      organizationId: ORGANIZATION_ID,
      namespacePath: fullPath,
      namespaceType: 'group',
      policyId,
      canUpdatePolicy: 'true',
      canDeletePolicy: 'true',
      listPath: RECORDED_GROUP_LIST_PATH,
      editPath: `${RECORDED_GROUP_LIST_PATH}/${policyId}/edit`,
    },
    location: `${RECORDED_GROUP_LIST_PATH}/${policyId}`,
  };
};

/**
 * Mounts the policy store detail page of a group or an organization.
 *
 * @param {Object} resource
 * @param {string} [resource.fullPath] - RECORDED_GROUP_PATH.
 * @param {string} [resource.organizationId] - The organization, instead of a path.
 * @param {string} resource.policyId - GROUP_POLICY_ID or ORGANIZATION_POLICY_ID.
 */
export function mountPolicyStoreDetail(resource) {
  const { dataset, location } = detailPageFor(resource);

  setWindowLocation(location);

  const el = document.createElement('div');
  el.id = 'js-policy-store-detail';
  Object.assign(el.dataset, dataset);
  document.body.appendChild(el);

  return registerBootstrappedApp(initPolicyStoreDetail(el));
}

// Hand-copied from ee/app/views/groups/security/policy_store/_editor.html.haml and
// ee/app/views/organizations/security/policy_store/edit.html.haml.
const editorPageFor = ({ fullPath, organizationId, policyId }) => {
  if (organizationId) {
    return {
      dataset: {
        organizationId,
        namespaceType: 'organization',
        policyId,
        listPath: ORGANIZATION_LIST_PATH,
      },
      namespaceType: NAMESPACE_TYPE_ORGANIZATION,
      location: `${ORGANIZATION_LIST_PATH}/${policyId}/edit`,
    };
  }

  if (fullPath !== RECORDED_GROUP_PATH) {
    throw new Error(
      `No policy store editor for "${fullPath}". Mount RECORDED_GROUP_PATH or an organization id.`,
    );
  }

  return {
    dataset: {
      namespacePath: fullPath,
      organizationId: ORGANIZATION_ID,
      listPath: RECORDED_GROUP_LIST_PATH,
      policyId,
    },
    namespaceType: NAMESPACE_TYPE_GROUP,
    location: `${RECORDED_GROUP_LIST_PATH}/${policyId}/edit`,
  };
};

/**
 * Mounts the policy store edit page of a group or an organization. The level is the second
 * argument of init_editor.js, as the page bundle passes it.
 *
 * @param {Object} resource
 * @param {string} [resource.fullPath] - RECORDED_GROUP_PATH.
 * @param {string} [resource.organizationId] - The organization, instead of a path.
 * @param {string} resource.policyId - GROUP_POLICY_ID or ORGANIZATION_POLICY_ID.
 */
export function mountPolicyStoreEditor(resource) {
  const { dataset, namespaceType, location } = editorPageFor(resource);

  setWindowLocation(location);

  const el = document.createElement('div');
  el.id = 'js-policy-store';
  Object.assign(el.dataset, dataset);
  document.body.appendChild(el);

  return registerBootstrappedApp(initPolicyStoreEditor(el, namespaceType));
}
