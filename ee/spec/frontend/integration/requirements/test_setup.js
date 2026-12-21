import listFixture from 'test_fixtures/graphql/requirements/integration/project_requirements_ee.query.graphql.json';
import initRequirements from 'ee/requirements/requirements_bundle';
import { registerBootstrappedApp, screen } from 'ee_jest/integration/helpers/test_helpers';

export const PROJECT_FULL_PATH = 'gitlab-org/gitlab';

export const REQUIREMENT_TITLES = listFixture.data.project.requirements.nodes.map(
  ({ title }) => title,
);

// Mirrors the dataset ee/app/views/projects/requirements_management/requirements/index.html.haml renders.
export function mountRequirementsApp(dataset = {}) {
  const el = document.createElement('div');
  el.id = 'js-requirements-app';

  Object.assign(el.dataset, {
    projectPath: PROJECT_FULL_PATH,
    opened: String(REQUIREMENT_TITLES.length),
    archived: '0',
    all: String(REQUIREMENT_TITLES.length),
    canCreateRequirement: 'true',
    currentUserEmail: 'user@example.com',
    descriptionPreviewPath: `/${PROJECT_FULL_PATH}/-/preview_markdown`,
    descriptionHelpPath: '/help/user/markdown.md',
    emptyStatePath: '/assets/illustrations/empty-todos-md.svg',
    requirementsImportCsvPath: `/${PROJECT_FULL_PATH}/-/requirements_management/requirements/import_csv`,
    ...dataset,
  });

  document.body.appendChild(el);

  return registerBootstrappedApp(initRequirements());
}

// The loading skeleton also renders `li.requirement`, so only items with a title count.
export const findRequirementItems = () =>
  Array.from(document.querySelectorAll('li.requirement')).filter((item) =>
    item.querySelector('.issue-title-text'),
  );

export const findFirstRequirement = () => findRequirementItems()[0] ?? null;

export const findEditButton = (item) => item?.querySelector('li.requirement-edit button') ?? null;

export const findDrawer = () => document.querySelector('.requirement-form-drawer');

export const findTitleInput = () => findDrawer()?.querySelector('input#issuable-title') ?? null;

export const findDescriptionInput = () =>
  findDrawer()?.querySelector('textarea#issuable-description') ?? null;

export const findSatisfiedCheckbox = () =>
  findDrawer()?.querySelector('input[type="checkbox"]') ?? null;

export const findSaveButton = () => screen.queryByTestId('requirement-save');
