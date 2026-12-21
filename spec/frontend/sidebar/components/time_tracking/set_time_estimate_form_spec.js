import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlModal, GlAlert, GlLink, GlFormInput } from '@gitlab/ui';
import setIssueTimeEstimateWithErrors from 'test_fixtures/graphql/issue_set_time_estimate_with_errors.json';
import setIssueTimeEstimateWithoutErrors from 'test_fixtures/graphql/issue_set_time_estimate_without_errors.json';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { stubComponent } from 'helpers/stub_component';
import SetTimeEstimateForm from '~/sidebar/components/time_tracking/set_time_estimate_form.vue';
import issueSetTimeEstimateMutation from '~/sidebar/queries/issue_set_time_estimate.mutation.graphql';
import updateWorkItemTimeTrackingMutation from '~/work_items/graphql/update_work_item_time_tracking.mutation.graphql';
import { updateWorkItemTimeTrackingMutationResponse } from 'jest/work_items/mock_data';

import {
  WORK_ITEM_TYPE_NAME_EPIC,
  WORK_ITEM_TYPE_NAME_INCIDENT,
  WORK_ITEM_TYPE_NAME_ISSUE,
  WORK_ITEM_TYPE_NAME_KEY_RESULT,
  WORK_ITEM_TYPE_NAME_OBJECTIVE,
  WORK_ITEM_TYPE_NAME_REQUIREMENTS,
  WORK_ITEM_TYPE_NAME_TASK,
  WORK_ITEM_TYPE_NAME_TEST_CASE,
  WORK_ITEM_TYPE_NAME_TICKET,
} from '~/work_items/constants';

import {
  TYPE_ISSUE,
  TYPE_EPIC,
  TYPE_MERGE_REQUEST,
  TYPE_ALERT,
  TYPE_INCIDENT,
  TYPE_TEST_CASE,
} from '~/issues/constants';

const mockProjectFullPath = 'group/project';
const mockMutationErrorMessage = setIssueTimeEstimateWithErrors.errors[0].message;
const mockIssuableIid = '1';
const mockMutationTimeEstimateInHumanReadableFormat = '1d 2h';
const mockTimeTrackingData = {
  timeEstimate: 3600,
  humanTimeEstimate: '1h',
};

const resolvedMutationWithoutErrorsMock = jest
  .fn()
  .mockResolvedValue(setIssueTimeEstimateWithoutErrors);
const resolvedMutationWithErrorsMock = jest.fn().mockResolvedValue(setIssueTimeEstimateWithErrors);

const rejectedMutationMock = jest.fn().mockRejectedValue();
const modalCloseMock = jest.fn();

const updateWorkItemTimeTrackingMutationHandler = jest
  .fn()
  .mockResolvedValue(updateWorkItemTimeTrackingMutationResponse);

describe('Set Time Estimate Form', () => {
  Vue.use(VueApollo);

  let wrapper;

  const findModal = () => wrapper.findComponent(GlModal);
  const findModalTitle = () => findModal().props('title');
  const findAlert = () => wrapper.findComponent(GlAlert);
  const findDocsLink = () => wrapper.findComponent(GlLink);
  const findGlFormInput = () => wrapper.findComponent(GlFormInput);
  const findSaveButton = () => findModal().props('actionPrimary');
  const findSaveButtonLoadingState = () => findSaveButton().attributes.loading;
  const findSaveButtonDisabledState = () => findSaveButton().attributes.disabled;
  const findResetButton = () => findModal().props('actionSecondary');
  const findResetButtonLoadingState = () => findResetButton().attributes.loading;
  const findResetButtonDisabledState = () => findResetButton().attributes.disabled;
  const findTimeEstiamteInput = () => wrapper.findByTestId('time-estimate');

  const triggerSave = () => {
    const mockEvent = { preventDefault: jest.fn() };
    findModal().vm.$emit('primary', mockEvent);
  };

  const triggerReset = () => {
    const mockEvent = { preventDefault: jest.fn() };
    findModal().vm.$emit('secondary', mockEvent);
  };

  const mountComponent = async ({
    timeTracking = mockTimeTrackingData,
    data,
    props,
    providedProps,
    mutationResolverMock = resolvedMutationWithoutErrorsMock,
  } = {}) => {
    wrapper = shallowMountExtended(SetTimeEstimateForm, {
      data() {
        return {
          ...data,
        };
      },
      provide: {
        issuableType: 'issue',
        ...providedProps,
      },
      propsData: {
        issuableIid: mockIssuableIid,
        fullPath: mockProjectFullPath,
        timeTracking,
        ...props,
      },
      apolloProvider: createMockApollo([
        [issueSetTimeEstimateMutation, mutationResolverMock],
        [updateWorkItemTimeTrackingMutation, updateWorkItemTimeTrackingMutationHandler],
      ]),
      stubs: {
        GlModal: stubComponent(GlModal, {
          methods: { close: modalCloseMock },
        }),
      },
    });

    findModal().vm.$emit('show');
    await nextTick();
  };

  describe('modal title', () => {
    describe('when the current estimate is 0', () => {
      beforeEach(async () => {
        await mountComponent({
          timeTracking: { timeEstimate: 0, humanTimeEstimate: '0h' },
          mutationResolverMock: resolvedMutationWithoutErrorsMock,
        });
      });

      it('is `Set time estimate`', () => {
        expect(findModalTitle()).toBe('Set time estimate');
      });
    });

    describe('when the current estimate is not 0', () => {
      beforeEach(async () => {
        await mountComponent();
      });

      it('is `Edit time estimate`', () => {
        expect(findModalTitle()).toBe('Edit time estimate');
      });
    });
  });

  describe('modal', () => {
    it('shows the provided human time estimate from the timeTracking prop', async () => {
      await mountComponent();

      expect(findTimeEstiamteInput().attributes('value')).toBe(
        mockTimeTrackingData.humanTimeEstimate,
      );
    });
  });

  describe('save button', () => {
    it('is not loading by default', async () => {
      await mountComponent();

      expect(findSaveButtonLoadingState()).toBe(false);
    });

    describe('when time estimate is empty', () => {
      beforeEach(async () => {
        await mountComponent({ data: { timeEstimate: '' } });
      });

      it('is disabled and not loading', () => {
        expect(findSaveButtonLoadingState()).toBe(false);
        expect(findSaveButtonDisabledState()).toBe(true);
      });
    });

    describe('when time estimate is not empty', () => {
      beforeEach(async () => {
        await mountComponent({
          data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
        });
      });

      it('is enabled and not loading', () => {
        expect(findSaveButtonLoadingState()).toBe(false);
        expect(findSaveButtonDisabledState()).toBe(false);
      });
    });

    describe('when the save button is clicked', () => {
      beforeEach(async () => {
        await mountComponent({
          data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
        });
        triggerSave();
        await nextTick();
      });

      it('is disabled and loading', () => {
        expect(findSaveButtonLoadingState()).toBe(true);
        expect(findSaveButtonDisabledState()).toBe(true);
      });
    });

    describe('when the reset button is clicked', () => {
      beforeEach(async () => {
        await mountComponent({
          data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
        });
        triggerReset();
        await nextTick();
      });

      it('is disabled and not loading', () => {
        expect(findSaveButtonLoadingState()).toBe(false);
        expect(findSaveButtonDisabledState()).toBe(true);
      });
    });

    describe('when the save button is clicked and the mutation had errors', () => {
      beforeEach(async () => {
        await mountComponent({
          data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
          mutationResolverMock: rejectedMutationMock,
        });

        triggerSave();

        await waitForPromises();
      });

      it('is enabled and not loading', () => {
        expect(rejectedMutationMock).toHaveBeenCalledWith({
          input: {
            projectPath: mockProjectFullPath,
            iid: mockIssuableIid,
            timeEstimate: mockMutationTimeEstimateInHumanReadableFormat,
          },
        });
        expect(findSaveButtonLoadingState()).toBe(false);
        expect(findSaveButtonDisabledState()).toBe(false);
      });
    });

    describe('when save button is clicked and the mutation returns errors', () => {
      beforeEach(async () => {
        await mountComponent({
          data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
          mutationResolverMock: resolvedMutationWithErrorsMock,
        });

        triggerSave();

        await waitForPromises();
      });

      it('is enabled and not loading', () => {
        expect(resolvedMutationWithErrorsMock).toHaveBeenCalledWith({
          input: {
            projectPath: mockProjectFullPath,
            iid: mockIssuableIid,
            timeEstimate: mockMutationTimeEstimateInHumanReadableFormat,
          },
        });
        expect(findSaveButtonLoadingState()).toBe(false);
        expect(findSaveButtonDisabledState()).toBe(false);
      });
    });

    it('closes the modal after submission and the mutation did not return any error', async () => {
      await mountComponent({
        data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
        mutationResolverMock: resolvedMutationWithoutErrorsMock,
      });

      triggerSave();

      await waitForPromises();

      expect(resolvedMutationWithoutErrorsMock).toHaveBeenCalledWith({
        input: {
          projectPath: mockProjectFullPath,
          iid: mockIssuableIid,
          timeEstimate: mockMutationTimeEstimateInHumanReadableFormat,
        },
      });
      expect(modalCloseMock).toHaveBeenCalled();
    });
  });

  describe('reset button', () => {
    describe('when the current estimate is 0', () => {
      beforeEach(async () => {
        await mountComponent({
          timeTracking: { timeEstimate: 0, humanTimeEstimate: '0h' },
          mutationResolverMock: resolvedMutationWithoutErrorsMock,
        });
      });

      it('is not visible', () => {
        expect(findResetButton()).toBe(null);
      });
    });

    it('is enabled and not loading even if time estimate is empty', async () => {
      await mountComponent({ data: { timeEstimate: '' } });

      expect(findResetButtonLoadingState()).toBe(false);
      expect(findResetButtonDisabledState()).toBe(false);
    });

    describe('when time estimate is not empty', () => {
      beforeEach(async () => {
        await mountComponent({
          data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
        });
      });

      it('is enabled and not loading', () => {
        expect(findResetButtonLoadingState()).toBe(false);
        expect(findResetButtonDisabledState()).toBe(false);
      });
    });

    describe('when the reset button is clicked', () => {
      beforeEach(async () => {
        await mountComponent({
          data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
        });
        triggerReset();
        await nextTick();
      });

      it('is disabled and loading', () => {
        expect(findResetButtonLoadingState()).toBe(true);
        expect(findResetButtonDisabledState()).toBe(true);
      });
    });

    describe('when the save button is clicked', () => {
      beforeEach(async () => {
        await mountComponent({
          data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
        });
        triggerSave();
        await nextTick();
      });

      it('is disabled and not loading', () => {
        expect(findResetButtonLoadingState()).toBe(false);
        expect(findResetButtonDisabledState()).toBe(true);
      });
    });

    describe('when the reset button is clicked and the mutation had errors', () => {
      beforeEach(async () => {
        await mountComponent({
          data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
          mutationResolverMock: rejectedMutationMock,
        });

        triggerReset();

        await waitForPromises();
      });

      it('is enabled and not loading', () => {
        expect(rejectedMutationMock).toHaveBeenCalledWith({
          input: {
            projectPath: mockProjectFullPath,
            iid: mockIssuableIid,
            timeEstimate: '0',
          },
        });
        expect(findSaveButtonLoadingState()).toBe(false);
        expect(findSaveButtonDisabledState()).toBe(false);
      });
    });

    describe('when reset button is clicked and the mutation returns errors', () => {
      beforeEach(async () => {
        await mountComponent({
          data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
          mutationResolverMock: resolvedMutationWithErrorsMock,
        });

        triggerReset();

        await waitForPromises();
      });

      it('is enabled and not loading', () => {
        expect(resolvedMutationWithErrorsMock).toHaveBeenCalledWith({
          input: {
            projectPath: mockProjectFullPath,
            iid: mockIssuableIid,
            timeEstimate: '0',
          },
        });
        expect(findSaveButtonLoadingState()).toBe(false);
        expect(findSaveButtonDisabledState()).toBe(false);
      });
    });

    it('closes the modal after submission and the mutation did not return any error', async () => {
      await mountComponent({
        data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
        mutationResolverMock: resolvedMutationWithoutErrorsMock,
      });

      triggerReset();

      await waitForPromises();
      await nextTick();

      expect(resolvedMutationWithoutErrorsMock).toHaveBeenCalledWith({
        input: {
          projectPath: mockProjectFullPath,
          iid: mockIssuableIid,
          timeEstimate: '0',
        },
      });
      expect(modalCloseMock).toHaveBeenCalled();
    });
  });

  describe('alert', () => {
    it('is hidden by default', async () => {
      await mountComponent();

      expect(findAlert().exists()).toBe(false);
    });

    describe('when saving a change', () => {
      it('shows an error if the submission fails with a handled error', async () => {
        await mountComponent({
          data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
          mutationResolverMock: resolvedMutationWithErrorsMock,
        });

        triggerSave();

        await waitForPromises();

        expect(findAlert().exists()).toBe(true);
        expect(findAlert().text()).toBe(mockMutationErrorMessage);
      });

      it('shows an error if the submission fails with an unhandled error', async () => {
        await mountComponent({
          data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
          mutationResolverMock: rejectedMutationMock,
        });

        triggerSave();

        await waitForPromises();

        expect(findAlert().exists()).toBe(true);
        expect(findAlert().text()).toBe('An error occurred while saving the time estimate.');
      });
    });

    describe('when resetting the time estimate', () => {
      it('shows an error if the submission fails with a handled error', async () => {
        await mountComponent({
          data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
          mutationResolverMock: resolvedMutationWithErrorsMock,
        });

        triggerReset();

        await waitForPromises();

        expect(findAlert().exists()).toBe(true);
        expect(findAlert().text()).toBe(mockMutationErrorMessage);
      });

      it('shows an error if the submission fails with an unhandled error', async () => {
        await mountComponent({
          data: { timeEstimate: mockMutationTimeEstimateInHumanReadableFormat },
          mutationResolverMock: rejectedMutationMock,
        });

        triggerReset();

        await waitForPromises();

        expect(findAlert().exists()).toBe(true);
        expect(findAlert().text()).toBe('An error occurred while saving the time estimate.');
      });
    });
  });

  describe('when type is coming from legacy issues type', () => {
    it.each`
      type                  | typeDescription
      ${TYPE_ISSUE}         | ${'issue'}
      ${TYPE_EPIC}          | ${'epic'}
      ${TYPE_MERGE_REQUEST} | ${'merge request'}
      ${TYPE_ALERT}         | ${'alert'}
      ${TYPE_INCIDENT}      | ${'incident'}
      ${TYPE_TEST_CASE}     | ${'test case'}
    `('the description mentions the correct issuable type', ({ type, typeDescription }) => {
      mountComponent({
        providedProps: { issuableType: type },
      });

      expect(wrapper.text()).toContain(`Set estimated time to complete this ${typeDescription}.`);
    });
  });

  describe('when type is coming from workItemType', () => {
    it.each`
      type                                | typeDescription
      ${TYPE_ISSUE}                       | ${'issue'}
      ${TYPE_EPIC}                        | ${'epic'}
      ${TYPE_ALERT}                       | ${'alert'}
      ${TYPE_INCIDENT}                    | ${'incident'}
      ${TYPE_TEST_CASE}                   | ${'test case'}
      ${WORK_ITEM_TYPE_NAME_EPIC}         | ${'epic'}
      ${WORK_ITEM_TYPE_NAME_INCIDENT}     | ${'incident'}
      ${WORK_ITEM_TYPE_NAME_ISSUE}        | ${'issue'}
      ${WORK_ITEM_TYPE_NAME_KEY_RESULT}   | ${'key result'}
      ${WORK_ITEM_TYPE_NAME_OBJECTIVE}    | ${'objective'}
      ${WORK_ITEM_TYPE_NAME_REQUIREMENTS} | ${'requirement'}
      ${WORK_ITEM_TYPE_NAME_TASK}         | ${'task'}
      ${WORK_ITEM_TYPE_NAME_TEST_CASE}    | ${'test case'}
      ${WORK_ITEM_TYPE_NAME_TICKET}       | ${'ticket'}
    `('the description mentions the correct work item type', ({ type, typeDescription }) => {
      mountComponent({
        props: { workItemId: 'gid://gitlab/WorkItem/1', workItemType: type },
        providedProps: { issuableType: null },
      });

      expect(wrapper.text()).toContain(`Set estimated time to complete this ${typeDescription}.`);
    });
  });

  describe('docs link message', () => {
    it('is present', async () => {
      await mountComponent();

      expect(findDocsLink().text()).toBe('How do I estimate and track time?');
      expect(findDocsLink().attributes('href')).toBe('/help/user/project/time_tracking.md');
    });
  });

  describe('with work item task', () => {
    beforeEach(() => {
      mountComponent({
        props: { workItemId: 'gid://gitlab/WorkItem/1', workItemType: 'Task' },
        providedProps: { issuableType: null },
      });
    });

    describe('when setting estimate', () => {
      beforeEach(async () => {
        findGlFormInput().vm.$emit('input', '2d');
        triggerSave();
        await waitForPromises();
      });

      it('calls mutation to update work item', () => {
        expect(updateWorkItemTimeTrackingMutationHandler).toHaveBeenCalledWith({
          input: {
            id: 'gid://gitlab/WorkItem/1',
            timeTrackingWidget: {
              timeEstimate: '2d',
            },
          },
        });
      });
    });
  });
});
