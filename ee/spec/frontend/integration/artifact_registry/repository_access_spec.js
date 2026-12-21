import { waitFor } from '@testing-library/vue';
import { ignoreConsoleMessages } from 'helpers/console_watcher';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import {
  expectGraphQLCalls,
  lastRequestVariables,
  snapshotRequests,
} from 'ee_jest/integration/core/operation_helpers';
import { setFeatureFlags, setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import {
  findButtonContainingText,
  findToastMessages,
  getText,
  screen,
  setInputValue,
  waitAndClick,
  waitForElement,
  waitForElementToBeNull,
  whenEnabled,
  within,
} from 'ee_jest/integration/helpers/test_helpers';
import currentUserAccess from './fixture_variants/current_user_access';
import revokeRole from './fixture_variants/revoke_role';
import roleAssignments from './fixture_variants/role_assignments';
import {
  accessRepository,
  candidateUser,
  currentMember,
  pagedMember,
  viewerMember,
} from './handlers';
import { mountArtifactRegistryApp } from './test_setup';

const { id: repositoryId, name: repositoryName } = accessRepository;
const CHANGES_NOTE = 'Changes might not take effect right away.';
const ORGANIZATION_ROLE_NOTE = 'This member may also have a role at the organization level.';

const findPanel = () => screen.queryByTestId('access-side-panel');
const withinPanel = (testId) => {
  const panel = findPanel();
  return panel ? within(panel).queryByTestId(testId) : null;
};
const findRows = () => Array.from(findPanel()?.querySelectorAll('tbody tr') ?? []);
const nameOf = (row) => getText(row.querySelector('.gl-avatar-labeled-label'));
const memberNames = () => findRows().map((row) => nameOf(row));
const findRow = (name) => findRows().find((row) => nameOf(row) === name) ?? null;
const roleOf = (name) => getText(findRow(name).querySelectorAll('td')[1]);

const findOpenModal = (testId) =>
  screen
    .queryAllByTestId(testId)
    .map((element) => element.closest('.modal') ?? element.querySelector('.modal'))
    .find((modal) => modal?.classList.contains('show')) ?? null;
const waitForModal = (testId) => waitForElement(() => findOpenModal(testId));
const confirmModal = (modal) =>
  waitAndClick(whenEnabled(() => modal.querySelector('.js-modal-action-primary')));

const viewAsNamespaceAdmin = () => {
  setQueryVariant(currentUserAccess).readsInheritedRoles();
  setQueryVariant(roleAssignments).withInheritedRoles();
};
const viewAsInheritedViewer = () => {
  setQueryVariant(currentUserAccess).retained();
  setQueryVariant(roleAssignments).ownInheritedRole();
};

const findRepositoryActionsToggle = () =>
  findButtonContainingText(`More actions for ${repositoryName}`, document.body);

const openAccessPanel = async () => {
  const toggle = await waitAndClick(findRepositoryActionsToggle);
  await waitAndClick(() =>
    findButtonContainingText('Manage access', toggle.closest('.gl-disclosure-dropdown')),
  );
  return waitForElement(findPanel);
};

const waitForMembers = (names) =>
  waitFor(() => {
    expect(memberNames()).toEqual(names);
  });

const chooseRowAction = async (name, text) => {
  const row = await waitForElement(() => findRow(name));
  const actions = within(row).getByTestId('member-actions');

  await waitAndClick(() => findButtonContainingText(`More actions for ${name}`, actions));
  await waitAndClick(() => findButtonContainingText(text, actions));
};

const openEditAccess = async (name) => {
  const row = await waitForElement(() => findRow(name));
  await waitAndClick(() => within(row).queryByLabelText(`Edit access for ${name}`));
  return waitForModal('edit-access-modal');
};

describe('Artifact Registry repository access', () => {
  setupBeforeEach(async () => {
    const portal = document.createElement('div');
    portal.id = 'contextual-panel-portal';
    document.body.appendChild(portal);

    setFeatureFlags({ artifactRegistryRepositoryRoleManagementUi: true });
    window.gon.current_user_id = getIdFromGraphQLId(currentMember.id);
    mountArtifactRegistryApp(`/${repositoryName}`);

    await waitForElement(findRepositoryActionsToggle);
  });

  afterEach(() => {
    document.getElementById('contextual-panel-portal')?.remove();
    sessionStorage.clear();
  });

  it('opens a region named by its title that holds the Organization access note', async () => {
    const panel = await openAccessPanel();
    const heading = within(panel).getByTestId('access-heading');

    expect(getText(heading)).toBe(`Access for ${repositoryName}`);
    expect(panel.getAttribute('role')).toBe('region');
    expect(panel.getAttribute('aria-labelledby')).toBe(heading.id);
    expect(getText(withinPanel('organization-access-note'))).toBe(
      'Members with a role in Organization access also have access to this repository.',
    );
    expect(withinPanel('organization-access-link').getAttribute('href')).toBe(
      '/o/default/-/settings/artifact_central',
    );
  });

  it('lists the direct members with their roles and marks the current user', async () => {
    await openAccessPanel();
    await waitForMembers([currentMember.name, viewerMember.name]);

    expect(roleOf(currentMember.name)).toBe('Artifact Admin');
    expect(roleOf(viewerMember.name)).toBe('Artifact Viewer');
    expect(within(findRow(currentMember.name)).queryByTestId('current-user-badge')).not.toBe(null);
    expect(within(findRow(viewerMember.name)).queryByTestId('current-user-badge')).toBe(null);
  });

  it("shows each member's inherited role after the direct role", async () => {
    viewAsNamespaceAdmin();
    await openAccessPanel();
    await waitForMembers([currentMember.name, viewerMember.name]);

    const rolesOf = (name) =>
      ['direct-role', 'inherited-role'].map((testId) =>
        getText(within(findRow(name)).getByTestId(testId)),
      );

    expect(rolesOf(currentMember.name)).toEqual([
      'Artifact Admin',
      'Inherited role: Artifact Admin Inherited',
    ]);
    expect(rolesOf(viewerMember.name)).toEqual([
      'Artifact Viewer',
      'Inherited role: Artifact Manager Inherited',
    ]);
  });

  it('says the repository has no direct members', async () => {
    setQueryVariant(roleAssignments).empty();
    await openAccessPanel();

    await waitFor(() => {
      expect(getText(withinPanel('direct-members-card'))).toContain(
        'There are no direct members for this repository.',
      );
    });
  });

  it('reads the next page with the cursor the first page handed back', async () => {
    setQueryVariant(roleAssignments).firstPage();
    await openAccessPanel();
    await waitForMembers([currentMember.name, viewerMember.name]);

    await waitAndClick(() => withinPanel('load-more'));

    await waitForMembers([currentMember.name, viewerMember.name, pagedMember.name]);
    expect(lastRequestVariables('getArtifactRegistryRepositoryRoleAssignments')).toEqual({
      resourceId: repositoryId,
      first: 100,
      after: 'page-2',
    });
    expect(withinPanel('load-more')).toBe(null);
  });

  it('explains a denied read and offers no retry', async () => {
    setQueryVariant(roleAssignments).denied();
    await openAccessPanel();

    const error = await waitForElement(() => withinPanel('direct-members-error'));

    expect(getText(error)).toBe("You don't have permission to view access for this repository.");
    expect(findButtonContainingText('Retry', error)).toBe(null);
    expect(findRows()).toHaveLength(0);
  });

  describe('when the members read fails', () => {
    beforeEach(async () => {
      setQueryVariant(roleAssignments).unavailable();
      await openAccessPanel();
    });

    it('shows the error, then lists the members once a retry succeeds', async () => {
      const error = await waitForElement(() => withinPanel('direct-members-error'));
      expect(getText(error)).toContain('Direct members could not be loaded.');

      setQueryVariant(roleAssignments).base();
      findButtonContainingText('Retry', error).click();

      await waitForMembers([currentMember.name, viewerMember.name]);
      expect(withinPanel('direct-members-error')).toBe(null);
    });
  });

  describe('when the inherited roles read fails', () => {
    beforeEach(async () => {
      setQueryVariant(currentUserAccess).readsInheritedRoles();
      setQueryVariant(roleAssignments).inheritedRoleError();
      await openAccessPanel();
    });

    it('lists the members without inherited roles, then shows them once a retry succeeds', async () => {
      const alert = await waitForElement(() => withinPanel('inherited-roles-error'));
      await waitForMembers([currentMember.name, viewerMember.name]);

      expect(getText(alert)).toContain('Inherited roles could not be loaded.');
      expect(withinPanel('inherited-role')).toBe(null);

      setQueryVariant(roleAssignments).withInheritedRoles();
      findButtonContainingText('Retry', alert).click();

      await waitForElementToBeNull(() => withinPanel('inherited-roles-error'));
      await waitFor(() => {
        expect(within(findRow(viewerMember.name)).queryByTestId('inherited-role')).not.toBe(null);
      });
    });
  });

  describe('removing a member', () => {
    it('asks to remove them and says their organization role is unaffected', async () => {
      await openAccessPanel();
      await chooseRowAction(viewerMember.name, 'Remove member');

      const modal = await waitForModal('revoke-access-modal');

      expect(getText(modal)).toContain(
        `Are you sure you want to remove ${viewerMember.name} from ${repositoryName}?`,
      );
      expect(getText(modal)).toContain(ORGANIZATION_ROLE_NOTE);
    });

    it('leaves the organization role out for a viewer who can read inherited roles', async () => {
      setQueryVariant(currentUserAccess).readsInheritedRoles();
      await openAccessPanel();
      await chooseRowAction(viewerMember.name, 'Remove member');

      const modal = await waitForModal('revoke-access-modal');

      expect(getText(modal)).toContain(`Are you sure you want to remove ${viewerMember.name}`);
      expect(getText(modal)).not.toContain(ORGANIZATION_ROLE_NOTE);
    });

    it('revokes their role, announces it, and drops their row', async () => {
      await openAccessPanel();
      await chooseRowAction(viewerMember.name, 'Remove member');
      const baseline = snapshotRequests();

      await confirmModal(await waitForModal('revoke-access-modal'));

      await waitForMembers([currentMember.name]);
      expect(findToastMessages()).toContain(
        `${viewerMember.name} was removed from ${repositoryName}. ${CHANGES_NOTE}`,
      );
      expect(lastRequestVariables('revokeArtifactRegistryRepositoryRole')).toEqual({
        input: { assigneeId: viewerMember.id, resourceId: repositoryId },
      });
      await waitFor(() => {
        expectGraphQLCalls(baseline, {
          expect: [
            'revokeArtifactRegistryRepositoryRole',
            'getArtifactRegistryRepositoryRoleAssignments',
          ],
          forbid: ['getArtifactRegistryRepositoryDetail'],
        });
      });
    });

    it('shows the errors the revoke returns and keeps their row', async () => {
      setQueryVariant(revokeRole).errors();
      await openAccessPanel();
      await chooseRowAction(viewerMember.name, 'Remove member');

      await confirmModal(await waitForModal('revoke-access-modal'));

      const errors = await waitForElement(() => withinPanel('remove-member-errors'));
      expect(getText(errors)).toBe('The Artifact Registry service is unavailable.');
      expect(memberNames()).toEqual([currentMember.name, viewerMember.name]);
    });
  });

  describe('leaving the repository', () => {
    // Leaving without access redirects; jsdom refuses and logs it. Ignoring the message keeps
    // the production `visitUrlWithAlerts` in the chain instead of mocking away part of the flow.
    ignoreConsoleMessages([/Not implemented: navigation/]);

    it('asks to leave and says the viewer loses access', async () => {
      await openAccessPanel();
      await chooseRowAction(currentMember.name, 'Leave repository');

      const modal = await waitForModal('revoke-access-modal');

      expect(getText(modal)).toContain(`Are you sure you want to leave ${repositoryName}?`);
      expect(getText(modal)).toContain("You'll lose access to this repository.");
    });

    it('names the inherited role the viewer keeps', async () => {
      viewAsInheritedViewer();
      await openAccessPanel();
      await waitFor(() => {
        expect(within(findRow(currentMember.name)).queryByTestId('inherited-role')).not.toBe(null);
      });
      await chooseRowAction(currentMember.name, 'Leave repository');

      const modal = await waitForModal('revoke-access-modal');

      expect(getText(modal)).toContain(
        "You'll still have access with your inherited Artifact Viewer role.",
      );
    });

    it('revokes the own role and carries the announcement to the repositories list', async () => {
      const visitUrlWithAlerts = jest.spyOn(
        jest.requireActual('@gitlab/frontend-utils'),
        'visitUrlWithAlerts',
      );
      await openAccessPanel();
      await chooseRowAction(currentMember.name, 'Leave repository');

      await confirmModal(await waitForModal('revoke-access-modal'));

      await waitFor(() => {
        expect(JSON.parse(sessionStorage.getItem('vueGlobalAlerts'))).toEqual([
          expect.objectContaining({
            id: 'artifact-registry-left-repository',
            message: `You left the "${repositoryName}" repository. ${CHANGES_NOTE}`,
            variant: 'info',
          }),
        ]);
      });
      expect(lastRequestVariables('revokeArtifactRegistryRepositoryRole')).toEqual({
        input: { assigneeId: currentMember.id, resourceId: repositoryId },
      });
      expect(visitUrlWithAlerts).toHaveBeenCalledWith(
        '/o/default/-/artifact_central/resolved-handle/repositories/',
        [expect.objectContaining({ id: 'artifact-registry-left-repository' })],
      );
    });

    it('keeps a viewer with inherited access on the repository and reads it again', async () => {
      viewAsInheritedViewer();
      await openAccessPanel();
      await chooseRowAction(currentMember.name, 'Leave repository');
      const baseline = snapshotRequests();

      await confirmModal(await waitForModal('revoke-access-modal'));

      await waitForElementToBeNull(findPanel);
      expect(findToastMessages()).toContain(
        `You left the "${repositoryName}" repository. ${CHANGES_NOTE}`,
      );
      await waitFor(() => {
        expectGraphQLCalls(baseline, {
          expect: ['revokeArtifactRegistryRepositoryRole', 'getArtifactRegistryRepositoryDetail'],
          forbid: ['getArtifactRegistryRepositoryRoleAssignments'],
        });
      });
      expect(sessionStorage.getItem('vueGlobalAlerts')).toBe(null);
    });
  });

  describe('editing access', () => {
    it("compares a member's direct and inherited permissions", async () => {
      viewAsNamespaceAdmin();
      await openAccessPanel();

      const modal = await openEditAccess(viewerMember.name);

      expect(getText(modal)).toContain(`Edit access for ${viewerMember.name}`);
      expect(getText(modal)).toContain('Inherited from Organization access');
      expect(within(modal).queryByTestId('role-permission-comparison')).not.toBe(null);
      expect(within(modal).queryByTestId('edit-access-organization-role')).toBe(null);
    });

    it('lists the inherited role in the own Edit access modal', async () => {
      viewAsInheritedViewer();
      await openAccessPanel();

      const modal = await openEditAccess(currentMember.name);

      const sources = Array.from(modal.querySelectorAll('tbody tr'), (row) =>
        Array.from(row.cells, (cell) => getText(cell)),
      );

      expect(sources).toContainEqual(['Inherited from Organization access', 'Artifact Viewer']);
      expect(within(modal).queryByTestId('edit-access-organization-role')).toBe(null);
    });

    it('grants the chosen role and shows it in the row without reading the members again', async () => {
      await openAccessPanel();
      const modal = await openEditAccess(viewerMember.name);
      expect(within(modal).queryByTestId('edit-access-organization-role')).not.toBe(null);

      await waitAndClick(() => modal.querySelector('[aria-haspopup="listbox"]'));
      await waitAndClick(() =>
        modal.querySelector('[data-testid="listbox-item-ARTIFACT_MANAGER"]'),
      );
      const baseline = snapshotRequests();
      await confirmModal(modal);

      await waitFor(() => {
        expect(roleOf(viewerMember.name)).toBe('Artifact Manager');
      });
      expect(findToastMessages()).toContain(
        `${viewerMember.name} is now Artifact Manager for ${repositoryName}. ${CHANGES_NOTE}`,
      );
      expect(lastRequestVariables('grantArtifactRegistryRepositoryRole')).toEqual({
        input: { assigneeId: viewerMember.id, resourceId: repositoryId, role: 'ARTIFACT_MANAGER' },
      });
      expectGraphQLCalls(baseline, {
        expect: ['grantArtifactRegistryRepositoryRole'],
        forbid: ['getArtifactRegistryRepositoryRoleAssignments'],
      });
    });
  });

  describe('adding members', () => {
    const openAddMembers = async () => {
      await openAccessPanel();
      await waitForMembers([currentMember.name, viewerMember.name]);
      await waitAndClick(() => withinPanel('add-members'));
      return waitForModal('add-members-modal');
    };

    it('names the repository the members join', async () => {
      const modal = await openAddMembers();

      expect(getText(within(modal).getByTestId('add-members-intro'))).toBe(
        `You're adding members to the ${repositoryName} repository.`,
      );
    });

    it('grants the default role to a found member, announces it, and lists them', async () => {
      const modal = await openAddMembers();

      setInputValue(within(modal).getByTestId('member-search'), 'casey');
      await waitAndClick(
        () => within(modal).queryByText(candidateUser.name)?.closest('button') ?? null,
      );
      await confirmModal(modal);

      await waitForMembers([currentMember.name, viewerMember.name, candidateUser.name]);
      expect(findToastMessages()).toContain(`1 member added as Artifact Viewer. ${CHANGES_NOTE}`);
      expect(lastRequestVariables('getArtifactRegistryRepositoryAssignableUsers')).toMatchObject({
        name: repositoryName,
        search: 'casey',
      });
      expect(lastRequestVariables('bulkGrantArtifactRegistryRepositoryRoles')).toEqual({
        input: {
          assignments: [
            { assigneeId: candidateUser.id, resourceId: repositoryId, role: 'ARTIFACT_VIEWER' },
          ],
        },
      });
    });
  });

  it('takes focus, closes on Escape, and gives focus back to the actions toggle', async () => {
    const panel = await openAccessPanel();
    await waitFor(() => {
      expect(document.activeElement).toBe(panel);
    });

    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));

    await waitForElementToBeNull(findPanel);
    expect(document.activeElement).toBe(findRepositoryActionsToggle());
  });
});
