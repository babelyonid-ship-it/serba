import { waitFor } from '@testing-library/vue';
import { ignoreConsoleMessages } from 'helpers/console_watcher';
import { apolloProvider } from '~/packages_and_registries/settings/project/graphql/index';
import { lastRequestVariables } from 'ee_jest/integration/core/operation_helpers';
import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import { selectOptionByText } from 'ee_jest/integration/helpers/registry_helpers';
import {
  findToastMessages,
  getText,
  screen,
  setInputValue,
  waitAndClick,
  waitForAssertion,
  waitForElement,
  whenEnabled,
  within,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  getProjectExpirationPolicy,
  updateContainerTagsExpirationPolicy,
} from './fixture_variants';
import { INVALID_REGEX_PROBLEM } from './fixture_variants/update_container_tags_expiration_policy';
import { PROJECT_FULL_PATH, PROJECT_SETTINGS_PATH, mountProjectCleanupTags } from './test_setup';

const sectionTestId = 'container-expiration-policy-project-settings';
const findSection = () => screen.queryByTestId(sectionTestId);

describe('Project > Settings > Packages and registries > Container registry cleanup policy', () => {
  // The save redirects to the settings page; jsdom refuses navigation and logs it.
  // Ignoring the message keeps the production `visitUrlWithAlerts` in the chain.
  ignoreConsoleMessages([/Not implemented: navigation/]);

  beforeEach(async () => {
    document.getElementById('gl-toaster')?.remove();
    sessionStorage.clear();
    await apolloProvider.defaultClient.cache.reset();
  });

  describe('with an expiration policy', () => {
    const waitForLoadedPolicy = async () => {
      const section = await waitForElement(findSection);
      await waitForAssertion(() => {
        expect(getText(within(section).queryByTestId('enable-toggle'))).toContain(
          'Enabled - tags that match the rules on this page are automatically scheduled for deletion.',
        );
      });

      return section;
    };

    const fillForm = async () => {
      const section = await waitForLoadedPolicy();
      await selectOptionByText(within(section).getByLabelText('Run cleanup:'), 'Every day');
      await selectOptionByText(
        within(section).getByLabelText('Keep the most recent:'),
        '50 tags per image name',
      );
      await setInputValue(within(section).getByLabelText('Keep tags matching:'), 'stable');
      await selectOptionByText(within(section).getByLabelText('Remove tags older than:'), '7 days');
      await setInputValue(within(section).getByLabelText('Remove tags matching:'), '.*-production');

      return section;
    };

    it('shows the cleanup policy section', async () => {
      mountProjectCleanupTags();

      await waitForAssertion(() => {
        expect(getText(findSection())).toContain('Container registry cleanup policies');
      });
    });

    it('saves the policy and redirects to the project settings with a success alert', async () => {
      const visitUrlWithAlerts = jest.spyOn(
        jest.requireActual('@gitlab/frontend-utils'),
        'visitUrlWithAlerts',
      );
      mountProjectCleanupTags();

      const section = await fillForm();
      await waitAndClick(whenEnabled(() => within(section).queryByTestId('save-button')));

      await waitFor(() => {
        expect(JSON.parse(sessionStorage.getItem('vueGlobalAlerts'))).toEqual([
          expect.objectContaining({
            id: 'container-expiration-policy-success',
            message: 'Cleanup policy successfully saved.',
            variant: 'success',
          }),
        ]);
      });
      expect(lastRequestVariables('updateContainerTagsExpirationPolicy')).toEqual({
        input: {
          projectPath: PROJECT_FULL_PATH,
          enabled: true,
          cadence: 'EVERY_DAY',
          keepN: 'FIFTY_TAGS',
          nameRegexKeep: 'stable',
          olderThan: 'SEVEN_DAYS',
          nameRegex: '.*-production',
        },
      });
      expect(visitUrlWithAlerts).toHaveBeenCalledWith(
        `${PROJECT_SETTINGS_PATH}#container-registry-settings`,
        [expect.objectContaining({ id: 'container-expiration-policy-success' })],
      );
    });

    describe('with an invalid regex', () => {
      beforeEach(() => {
        setQueryVariant(updateContainerTagsExpirationPolicy).invalidRegex();
      });

      it('does not save the policy and shows the regex error', async () => {
        mountProjectCleanupTags();

        const section = await waitForLoadedPolicy();
        await setInputValue(
          within(section).getByLabelText('Remove tags matching:'),
          '*-production',
        );
        await waitAndClick(whenEnabled(() => within(section).queryByTestId('save-button')));

        await waitForAssertion(() => {
          expect(findToastMessages()).toContain(
            'Something went wrong while updating the cleanup policy.',
          );
        });
        expect(getText(section.querySelector('#remove-regex-form-group'))).toContain(
          INVALID_REGEX_PROBLEM.message,
        );
        expect(lastRequestVariables('updateContainerTagsExpirationPolicy')).toMatchObject({
          input: { nameRegex: '*-production' },
        });
        expect(sessionStorage.getItem('vueGlobalAlerts')).toBeNull();
      });
    });
  });

  describe('without an expiration policy', () => {
    beforeEach(() => {
      setQueryVariant(getProjectExpirationPolicy).withoutPolicy();
    });

    describe('with historic entries enabled', () => {
      it('shows the form with the policy disabled', async () => {
        mountProjectCleanupTags({ enableHistoricEntries: 'true' });

        const section = await waitForElement(findSection);
        await waitForAssertion(() => {
          expect(
            within(section).getByTestId('save-button').querySelector('.gl-spinner-container'),
          ).toBeNull();
        });
        await waitForAssertion(() => {
          expect(getText(within(section).queryByTestId('enable-toggle'))).toContain(
            'Disabled - tags will not be automatically deleted.',
          );
        });
      });
    });

    describe('with historic entries disabled', () => {
      it('shows the disabled alert instead of the form', async () => {
        mountProjectCleanupTags({ enableHistoricEntries: 'false' });

        await waitForAssertion(() => {
          expect(getText(findSection().querySelector('.gl-alert-title'))).toBe(
            'Cleanup policy for tags is disabled',
          );
        });
        expect(within(findSection()).queryByTestId('save-button')).toBeNull();
      });
    });
  });
});
