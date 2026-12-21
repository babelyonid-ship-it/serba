import { fireEvent } from '@testing-library/vue';
import { apolloProvider } from '~/packages_and_registries/settings/project/graphql/index';
import { lastRequestVariables } from 'ee_jest/integration/core/operation_helpers';
import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import {
  findToastMessages,
  getText,
  screen,
  setInputValue,
  waitAndClick,
  waitForAssertion,
  waitForElement,
  within,
} from 'ee_jest/integration/helpers/test_helpers';
import { findShownModal, selectOptionByText } from 'ee_jest/integration/helpers/registry_helpers';
import {
  getProjectContainerProtectionRepositoryRules,
  getProjectContainerProtectionTagRules,
  getProjectExpirationPolicyEnabled,
  getProjectPackageProtectionRules,
} from './fixture_variants';
import {
  CLEANUP_SETTINGS_PATH,
  CONTAINER_REGISTRY_SECTION_ID,
  PACKAGE_REGISTRY_SECTION_ID,
  PROJECT_FULL_PATH,
  mountProjectRegistrySettings,
} from './test_setup';

const expectDrawerClosed = () => expect(document.querySelector('.gl-drawer')).toBeNull();

// The rule components mount their delete modal on click, and a hidden modal renders no DOM.
// `fireEvent` waits for Vue to flush, so the second click reaches the mounted modal and shows it.
const openDeleteModal = async (sectionTestId) => {
  const button = await waitForElement(() => {
    const section = screen.queryByTestId(sectionTestId);
    return section ? within(section).queryByRole('button', { name: 'Delete' }) : null;
  });
  await fireEvent.click(button);
  await fireEvent.click(button);

  return waitForElement(findShownModal);
};

describe('Project > Settings > Packages and registries', () => {
  beforeEach(async () => {
    document.getElementById('gl-toaster')?.remove();
    await apolloProvider.defaultClient.cache.reset();
  });

  describe('Package protection rules', () => {
    const sectionTestId = 'project-packages-protection-rules-settings';
    const existingRule =
      getProjectPackageProtectionRules.WITH_RULE.data.project.packagesProtectionRules.nodes[0];

    it('shows the Protected packages section', async () => {
      mountProjectRegistrySettings({}, PACKAGE_REGISTRY_SECTION_ID);

      await waitForAssertion(() => {
        expect(getText(screen.queryByTestId(sectionTestId))).toContain('Protected packages');
      });
    });

    it('creates a protection rule', async () => {
      mountProjectRegistrySettings({}, PACKAGE_REGISTRY_SECTION_ID);

      await waitAndClick(() => {
        const section = screen.queryByTestId(sectionTestId);
        return section
          ? within(section).queryByRole('button', { name: 'Add protection rule' })
          : null;
      });

      const form = await waitForElement(() =>
        screen.queryByTestId('packages-protection-rule-form'),
      );
      await setInputValue(within(form).getByLabelText('Name pattern'), 'v.*');
      await selectOptionByText(within(form).getByLabelText('Type'), 'PyPI');
      await selectOptionByText(
        within(form).getByLabelText('Minimum access level for push'),
        'Owner',
      );
      await fireEvent.click(within(form).getByRole('button', { name: 'Add rule' }));

      await waitForAssertion(() => {
        const section = screen.queryByTestId(sectionTestId);
        expect(getText(section)).toContain('v.*');
        expect(getText(section)).toContain('PyPI');
        expect(getText(within(section).queryByTestId('minimum-access-level-push-value'))).toBe(
          'Owner',
        );
        expect(findToastMessages()).toContain('Package protection rule created.');
        expectDrawerClosed();
      });

      expect(lastRequestVariables('createPackagesProtectionRule')).toMatchObject({
        input: {
          projectPath: PROJECT_FULL_PATH,
          packageNamePattern: 'v.*',
          packageType: 'PYPI',
          minimumAccessLevelForPush: 'OWNER',
        },
      });
    });

    describe('with existing protection rule', () => {
      beforeEach(() => {
        setQueryVariant(getProjectPackageProtectionRules).withRule();
      });

      it('displays the existing rule', async () => {
        mountProjectRegistrySettings({}, PACKAGE_REGISTRY_SECTION_ID);

        await waitForAssertion(() => {
          const section = screen.queryByTestId(sectionTestId);
          expect(getText(section)).toContain(existingRule.packageNamePattern);
          expect(getText(within(section).queryByTestId('package-type'))).toBe('npm');
          expect(getText(within(section).queryByTestId('minimum-access-level-push-value'))).toBe(
            'Maintainer',
          );
        });
      });

      it('updates the rule', async () => {
        mountProjectRegistrySettings({}, PACKAGE_REGISTRY_SECTION_ID);

        await waitAndClick(() => {
          const section = screen.queryByTestId(sectionTestId);
          return section ? within(section).queryByRole('button', { name: 'Edit' }) : null;
        });

        const form = await waitForElement(() =>
          screen.queryByTestId('packages-protection-rule-form'),
        );
        await setInputValue(within(form).getByLabelText('Name pattern'), 'v1.*');
        await selectOptionByText(within(form).getByLabelText('Type'), 'PyPI');
        await selectOptionByText(
          within(form).getByLabelText('Minimum access level for push'),
          'Administrator',
        );
        await fireEvent.click(within(form).getByRole('button', { name: 'Save changes' }));

        await waitForAssertion(() => {
          const section = screen.queryByTestId(sectionTestId);
          expect(getText(section)).toContain('v1.*');
          expect(getText(within(section).queryByTestId('package-type'))).toBe('PyPI');
          expect(getText(within(section).queryByTestId('minimum-access-level-push-value'))).toBe(
            'Administrator',
          );
          expect(findToastMessages()).toContain('Changes saved.');
          expectDrawerClosed();
        });

        expect(lastRequestVariables('updatePackagesProtectionRule')).toMatchObject({
          input: {
            id: existingRule.id,
            packageNamePattern: 'v1.*',
            packageType: 'PYPI',
            minimumAccessLevelForPush: 'ADMIN',
          },
        });
      });

      it('deletes the rule', async () => {
        mountProjectRegistrySettings({}, PACKAGE_REGISTRY_SECTION_ID);

        const modal = await openDeleteModal(sectionTestId);
        await fireEvent.click(
          within(modal).getByRole('button', { name: 'Delete package protection rule' }),
        );

        await waitForAssertion(() => {
          const section = screen.queryByTestId(sectionTestId);
          expect(getText(section)).not.toContain(existingRule.packageNamePattern);
          expect(findToastMessages()).toContain('Package protection rule deleted.');
        });

        expect(lastRequestVariables('deletePackagesProtectionRule')).toEqual({
          input: { id: existingRule.id },
        });
      });
    });
  });

  describe('Container protection repository rules', () => {
    const sectionTestId = 'project-container-repository-protection-rules-settings';
    const existingRule =
      getProjectContainerProtectionRepositoryRules.WITH_RULE.data.project
        .containerProtectionRepositoryRules.nodes[0];

    it('shows the Protected container repositories section', async () => {
      mountProjectRegistrySettings({}, CONTAINER_REGISTRY_SECTION_ID);

      await waitForAssertion(() => {
        expect(getText(screen.queryByTestId(sectionTestId))).toContain(
          'Protected container repositories',
        );
      });
    });

    it('creates a rule', async () => {
      mountProjectRegistrySettings({}, CONTAINER_REGISTRY_SECTION_ID);

      await waitAndClick(() => {
        const section = screen.queryByTestId(sectionTestId);
        return section
          ? within(section).queryByRole('button', { name: 'Add protection rule' })
          : null;
      });

      const section = screen.queryByTestId(sectionTestId);
      const pattern = `${PROJECT_FULL_PATH}/*test*`;
      await setInputValue(
        await waitForElement(() => within(section).queryByLabelText('Repository path pattern')),
        pattern,
      );
      await selectOptionByText(
        within(section).getByLabelText('Minimum access level for push'),
        'Owner',
      );
      await selectOptionByText(
        within(section).getByLabelText('Minimum access level for delete'),
        'Developer (default)',
      );
      await fireEvent.click(within(section).getByRole('button', { name: 'Add rule' }));

      await waitForAssertion(() => {
        const updatedSection = screen.queryByTestId(sectionTestId);
        expect(getText(updatedSection)).toContain(pattern);
        expect(
          getText(within(updatedSection).queryByTestId('minimum-access-level-push-value')),
        ).toBe('Owner');
        expect(
          getText(within(updatedSection).queryByTestId('minimum-access-level-delete-value')),
        ).toBe('Developer (default)');
        expect(findToastMessages()).toContain('Protection rule created.');
        expectDrawerClosed();
      });

      expect(lastRequestVariables('createContainerProtectionRepositoryRule')).toMatchObject({
        input: {
          projectPath: PROJECT_FULL_PATH,
          repositoryPathPattern: pattern,
          minimumAccessLevelForPush: 'OWNER',
        },
      });
    });

    describe('with existing protection rule', () => {
      beforeEach(() => {
        setQueryVariant(getProjectContainerProtectionRepositoryRules).withRule();
      });

      it('renders the rule', async () => {
        mountProjectRegistrySettings({}, CONTAINER_REGISTRY_SECTION_ID);

        await waitForAssertion(() => {
          const section = screen.queryByTestId(sectionTestId);
          expect(getText(section)).toContain(existingRule.repositoryPathPattern);
          expect(getText(within(section).queryByTestId('minimum-access-level-push-value'))).toBe(
            'Maintainer',
          );
          expect(getText(within(section).queryByTestId('minimum-access-level-delete-value'))).toBe(
            'Owner',
          );
        });
      });

      it('updates the rule', async () => {
        mountProjectRegistrySettings({}, CONTAINER_REGISTRY_SECTION_ID);

        await waitAndClick(() => {
          const section = screen.queryByTestId(sectionTestId);
          return section ? within(section).queryByRole('button', { name: 'Edit' }) : null;
        });

        const section = screen.queryByTestId(sectionTestId);
        const updatedPattern = `${PROJECT_FULL_PATH}/*test*-updated`;
        await setInputValue(
          within(section).getByLabelText('Repository path pattern'),
          updatedPattern,
        );
        await selectOptionByText(
          within(section).getByLabelText('Minimum access level for push'),
          'Administrator',
        );
        await fireEvent.click(within(section).getByRole('button', { name: 'Save changes' }));

        await waitForAssertion(() => {
          const updatedSection = screen.queryByTestId(sectionTestId);
          expect(getText(updatedSection)).toContain(updatedPattern);
          expect(
            getText(within(updatedSection).queryByTestId('minimum-access-level-push-value')),
          ).toBe('Administrator');
          expect(
            getText(within(updatedSection).queryByTestId('minimum-access-level-delete-value')),
          ).toBe('Owner');
          expect(findToastMessages()).toContain('Changes saved.');
          expectDrawerClosed();
        });

        expect(lastRequestVariables('updateContainerProtectionRepositoryRule')).toMatchObject({
          input: {
            id: existingRule.id,
            repositoryPathPattern: updatedPattern,
            minimumAccessLevelForPush: 'ADMIN',
          },
        });
      });

      it('deletes the rule', async () => {
        mountProjectRegistrySettings({}, CONTAINER_REGISTRY_SECTION_ID);

        const modal = await openDeleteModal(sectionTestId);
        await fireEvent.click(
          within(modal).getByRole('button', { name: 'Delete container protection rule' }),
        );

        await waitForAssertion(() => {
          const section = screen.queryByTestId(sectionTestId);
          expect(getText(section)).not.toContain(existingRule.repositoryPathPattern);
          expect(findToastMessages()).toContain('Container protection rule deleted.');
        });

        expect(lastRequestVariables('deleteContainerProtectionRepositoryRule')).toEqual({
          input: { id: existingRule.id },
        });
      });
    });
  });

  describe('Container protection tag rules', () => {
    const sectionTestId = 'project-container-protection-tag-rules-settings';
    const existingRule =
      getProjectContainerProtectionTagRules.WITH_RULE.data.project.containerProtectionTagRules
        .nodes[0];

    it('shows the Protected container image tags section', async () => {
      mountProjectRegistrySettings({}, CONTAINER_REGISTRY_SECTION_ID);

      await waitForAssertion(() => {
        expect(getText(screen.queryByTestId(sectionTestId))).toContain(
          'Protected container image tags',
        );
      });
    });

    it('creates a rule', async () => {
      mountProjectRegistrySettings({}, CONTAINER_REGISTRY_SECTION_ID);

      await waitAndClick(() => {
        const section = screen.queryByTestId(sectionTestId);
        return section
          ? within(section).queryByRole('button', { name: 'Add protection rule' })
          : null;
      });

      const section = screen.queryByTestId(sectionTestId);
      await setInputValue(within(section).getByLabelText('Protect container tags matching'), 'v.*');
      await selectOptionByText(
        within(section).getByLabelText('Minimum role allowed to push'),
        'Owner',
      );
      await selectOptionByText(
        within(section).getByLabelText('Minimum role allowed to delete'),
        'Administrator',
      );
      await fireEvent.click(within(section).getByRole('button', { name: 'Add rule' }));

      await waitForAssertion(() => {
        const updatedSection = screen.queryByTestId(sectionTestId);
        expect(getText(updatedSection)).toContain('v.*');
        expect(getText(updatedSection)).toContain('Owner');
        expect(getText(updatedSection)).toContain('Administrator');
        expect(findToastMessages()).toContain('Container protection rule created.');
        expectDrawerClosed();
      });

      expect(lastRequestVariables('createContainerProtectionTagRule')).toMatchObject({
        input: {
          projectPath: PROJECT_FULL_PATH,
          tagNamePattern: 'v.*',
          minimumAccessLevelForPush: 'OWNER',
          minimumAccessLevelForDelete: 'ADMIN',
        },
      });
    });

    describe('with existing protection rule', () => {
      beforeEach(() => {
        setQueryVariant(getProjectContainerProtectionTagRules).withRule();
      });

      it('renders the rule', async () => {
        mountProjectRegistrySettings({}, CONTAINER_REGISTRY_SECTION_ID);

        await waitForAssertion(() => {
          const section = screen.queryByTestId(sectionTestId);
          expect(getText(section)).toContain(existingRule.tagNamePattern);
          expect(getText(section)).toContain('Maintainer');
          expect(getText(section)).toContain('Owner');
        });
      });

      it('updates the rule', async () => {
        mountProjectRegistrySettings({}, CONTAINER_REGISTRY_SECTION_ID);

        await waitAndClick(() => {
          const section = screen.queryByTestId(sectionTestId);
          return section ? within(section).queryByRole('button', { name: 'Edit' }) : null;
        });

        const section = screen.queryByTestId(sectionTestId);
        await setInputValue(
          within(section).getByLabelText('Protect container tags matching'),
          'v1.*',
        );
        await selectOptionByText(
          within(section).getByLabelText('Minimum role allowed to push'),
          'Maintainer',
        );
        await selectOptionByText(
          within(section).getByLabelText('Minimum role allowed to delete'),
          'Maintainer',
        );
        await fireEvent.click(within(section).getByRole('button', { name: 'Save changes' }));

        await waitForAssertion(() => {
          const updatedSection = screen.queryByTestId(sectionTestId);
          expect(getText(updatedSection)).toContain('v1.*');
          expect(
            getText(within(updatedSection).queryByTestId('minimum-access-level-push-value')),
          ).toBe('Maintainer');
          expect(
            getText(within(updatedSection).queryByTestId('minimum-access-level-delete-value')),
          ).toBe('Maintainer');
          expect(findToastMessages()).toContain('Container protection rule updated.');
          expectDrawerClosed();
        });

        expect(lastRequestVariables('updateContainerProtectionTagRule')).toMatchObject({
          input: {
            id: existingRule.id,
            tagNamePattern: 'v1.*',
            minimumAccessLevelForPush: 'MAINTAINER',
            minimumAccessLevelForDelete: 'MAINTAINER',
          },
        });
      });

      it('deletes the rule', async () => {
        mountProjectRegistrySettings({}, CONTAINER_REGISTRY_SECTION_ID);

        await waitAndClick(() => {
          const section = screen.queryByTestId(sectionTestId);
          return section ? within(section).queryByRole('button', { name: 'Delete' }) : null;
        });

        const modal = await waitForElement(findShownModal);
        await fireEvent.click(within(modal).getByRole('button', { name: 'Delete rule' }));

        await waitForAssertion(() => {
          expect(lastRequestVariables('deleteContainerProtectionTagRule')).toEqual({
            input: { id: existingRule.id },
          });
          const section = screen.queryByTestId(sectionTestId);
          expect(within(section).queryByTestId('empty-text')).not.toBeNull();
          expect(getText(section)).not.toContain(existingRule.tagNamePattern);
          expect(findToastMessages()).toContain('Container protection rule deleted.');
        });
      });
    });
  });

  describe('Cleanup policies', () => {
    const sectionTestId = 'container-expiration-policy-project-settings';

    it('shows the cleanup policies section and link to edit cleanup rules', async () => {
      mountProjectRegistrySettings({}, CONTAINER_REGISTRY_SECTION_ID);

      await waitForAssertion(() => {
        const section = screen.queryByTestId(sectionTestId);
        expect(getText(section)).toContain('Container registry cleanup policies');
        const link = within(section).queryByRole('link', { name: 'Edit cleanup rules' });
        expect(link).not.toBeNull();
        expect(link.getAttribute('href')).toBe(CLEANUP_SETTINGS_PATH);
      });
    });

    describe('without an expiration policy', () => {
      beforeEach(() => {
        setQueryVariant(getProjectExpirationPolicyEnabled).withoutPolicy();
      });

      describe('when historic entries are enabled', () => {
        it('shows the Set cleanup rules link', async () => {
          mountProjectRegistrySettings(
            { enableHistoricEntries: 'true' },
            CONTAINER_REGISTRY_SECTION_ID,
          );

          await waitForAssertion(() => {
            const section = screen.queryByTestId(sectionTestId);
            const link = within(section).queryByRole('link', { name: 'Set cleanup rules' });
            expect(link).not.toBeNull();
            expect(link.getAttribute('href')).toBe(CLEANUP_SETTINGS_PATH);
          });
        });
      });

      describe('when historic entries are disabled', () => {
        it('shows the disabled alert', async () => {
          mountProjectRegistrySettings(
            { enableHistoricEntries: 'false' },
            CONTAINER_REGISTRY_SECTION_ID,
          );

          await waitForAssertion(() => {
            const section = screen.queryByTestId(sectionTestId);
            expect(getText(section.querySelector('.gl-alert-title'))).toBe(
              'Cleanup policy for tags is disabled',
            );
          });
        });
      });
    });
  });
});
