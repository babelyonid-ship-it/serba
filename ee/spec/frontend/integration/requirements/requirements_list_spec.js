import {
  getText,
  findToastMessages,
  setInputValue,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  expectGraphQLCalls,
  lastRequestVariables,
  snapshotRequests,
} from 'ee_jest/integration/core/operation_helpers';
import {
  findDescriptionInput,
  findEditButton,
  findFirstRequirement,
  findSatisfiedCheckbox,
  findSaveButton,
  findTitleInput,
  mountRequirementsApp,
  REQUIREMENT_TITLES,
} from './test_setup';

describe('Requirements list', () => {
  describe('when editing a requirement', () => {
    const [firstTitle] = REQUIREMENT_TITLES;
    const newTitle = `${firstTitle}Foobar`;

    setupBeforeEach(async () => {
      mountRequirementsApp();

      await waitForElement(findFirstRequirement);
    });

    it('updates the title, description and satisfied state in the list', async () => {
      await waitAndClick(() => findEditButton(findFirstRequirement()));

      const titleInput = await waitForElement(findTitleInput);
      setInputValue(titleInput, newTitle);
      setInputValue(await waitForElement(findDescriptionInput), 'Sample descriptionBaz');
      (await waitForElement(findSatisfiedCheckbox)).click();

      const baseline = snapshotRequests();
      await waitAndClick(findSaveButton);

      await waitForAssertion(() => {
        expect(findToastMessages()).toContain('Requirement REQ-1 has been updated');
      });

      const item = findFirstRequirement();
      expect(item.querySelector('.issue-title-text').textContent).toBe(newTitle);
      expect(getText(item.querySelector('.requirement-status-badge'))).toContain('satisfied');
      expectGraphQLCalls(baseline, {
        expect: ['updateRequirement'],
        forbid: ['projectRequirementsEE'],
      });
      expect(lastRequestVariables('updateRequirement').updateRequirementInput).toMatchObject({
        iid: '1',
        title: newTitle,
        description: 'Sample descriptionBaz',
        lastTestReportState: 'PASSED',
      });
    });
  });
});
