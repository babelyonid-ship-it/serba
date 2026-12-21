import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import {
  GlAlert,
  GlFormGroup,
  GlModal,
  GlFormInput,
  GlDatepicker,
  GlFormTextarea,
  GlFormCharacterCount,
  GlLink,
} from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { stubComponent } from 'helpers/stub_component';
import { convertToGraphQLId } from '~/graphql_shared/utils';
import { newDate } from '~/lib/utils/datetime_utility';
import CreateTimelogForm from '~/sidebar/components/time_tracking/create_timelog_form.vue';
import createTimelogMutation from '~/sidebar/queries/create_timelog.mutation.graphql';
import { TYPENAME_ISSUE, TYPENAME_MERGE_REQUEST } from '~/graphql_shared/constants';
import { SUMMARY_MAX_LENGTH } from '~/sidebar/components/time_tracking/constants';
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

const mockMutationErrorMessage = 'Example error message';

const resolvedMutationWithoutErrorsMock = jest.fn().mockResolvedValue({
  data: {
    timelogCreate: {
      errors: [],
      timelog: {
        id: 'gid://gitlab/Timelog/1',
        issue: {},
        mergeRequest: {},
      },
    },
  },
});

const resolvedMutationWithErrorsMock = jest.fn().mockResolvedValue({
  data: {
    timelogCreate: {
      errors: [{ message: mockMutationErrorMessage }],
      timelog: null,
    },
  },
});

const rejectedMutationMock = jest.fn().mockRejectedValue();
const modalCloseMock = jest.fn();

const updateWorkItemTimeTrackingMutationHandler = jest
  .fn()
  .mockResolvedValue(updateWorkItemTimeTrackingMutationResponse);

describe('Create Timelog Form', () => {
  Vue.use(VueApollo);

  let wrapper;

  const findForm = () => wrapper.find('form');
  const findModal = () => wrapper.findComponent(GlModal);
  const findAlert = () => wrapper.findComponent(GlAlert);
  const findDocsLink = () => wrapper.findComponent(GlLink);
  const findSaveButton = () => findModal().props('actionPrimary');
  const findSaveButtonLoadingState = () => findSaveButton().attributes.loading;
  const findSaveButtonDisabledState = () => findSaveButton().attributes.disabled;
  const findGlFormInput = () => wrapper.findComponent(GlFormInput);
  const findGlDatepicker = () => wrapper.findComponent(GlDatepicker);
  const findGlFormTextarea = () => wrapper.findComponent(GlFormTextarea);
  const findGlFormCharacterCount = () => wrapper.findComponent(GlFormCharacterCount);

  const submitForm = () => findForm().trigger('submit');

  const mountComponent = (
    { props, providedProps } = {},
    mutationResolverMock = rejectedMutationMock,
  ) => {
    wrapper = shallowMountExtended(CreateTimelogForm, {
      provide: {
        issuableType: 'issue',
        ...providedProps,
      },
      propsData: {
        issuableId: '1',
        ...props,
      },
      apolloProvider: createMockApollo([
        [createTimelogMutation, mutationResolverMock],
        [updateWorkItemTimeTrackingMutation, updateWorkItemTimeTrackingMutationHandler],
      ]),
      stubs: {
        GlFormGroup,
        GlModal: stubComponent(GlModal, {
          methods: { close: modalCloseMock },
        }),
      },
    });
  };

  describe('save button', () => {
    it('is disabled and not loading by default', () => {
      mountComponent();

      expect(findSaveButtonLoadingState()).toBe(false);
      expect(findSaveButtonDisabledState()).toBe(true);
    });

    describe('when time spent is not empty', () => {
      beforeEach(async () => {
        mountComponent();
        await findGlFormInput().vm.$emit('input', '2d');
      });

      it('is enabled and not loading', () => {
        expect(findSaveButtonLoadingState()).toBe(false);
        expect(findSaveButtonDisabledState()).toBe(false);
      });
    });

    describe('when the form is submitted', () => {
      beforeEach(async () => {
        mountComponent();
        await findGlFormInput().vm.$emit('input', '2d');
        submitForm();
        await nextTick();
      });

      it('is disabled and loading', () => {
        expect(findSaveButtonLoadingState()).toBe(true);
        expect(findSaveButtonDisabledState()).toBe(true);
      });
    });

    describe('when form is submitted and the mutation has errors', () => {
      beforeEach(async () => {
        mountComponent();
        await findGlFormInput().vm.$emit('input', '2d');

        submitForm();

        await waitForPromises();
      });

      it('is enabled and not loading', () => {
        expect(rejectedMutationMock).toHaveBeenCalled();
        expect(findSaveButtonLoadingState()).toBe(false);
        expect(findSaveButtonDisabledState()).toBe(false);
      });
    });

    describe('when form is submitted and the mutation returns errors', () => {
      beforeEach(async () => {
        mountComponent({}, resolvedMutationWithErrorsMock);
        await findGlFormInput().vm.$emit('input', '2d');

        submitForm();

        await waitForPromises();
      });

      it('is enabled and not loading', () => {
        expect(resolvedMutationWithErrorsMock).toHaveBeenCalled();
        expect(findSaveButtonLoadingState()).toBe(false);
        expect(findSaveButtonDisabledState()).toBe(false);
      });
    });
  });

  describe('form', () => {
    describe('when the form is incomplete', () => {
      beforeEach(async () => {
        mountComponent();
        submitForm();
        await waitForPromises();
      });

      it('does not call any mutation', () => {
        expect(rejectedMutationMock).not.toHaveBeenCalled();
      });
    });

    it('closes the modal after a successful mutation', async () => {
      mountComponent({}, resolvedMutationWithoutErrorsMock);
      await findGlFormInput().vm.$emit('input', '2d');

      submitForm();

      await waitForPromises();
      await nextTick();

      expect(modalCloseMock).toHaveBeenCalled();
    });

    describe('when spentAt is not specified by the user', () => {
      let timeSpent;

      beforeEach(async () => {
        timeSpent = '2d';
        mountComponent({}, resolvedMutationWithoutErrorsMock);
        await findGlFormInput().vm.$emit('input', timeSpent);
        submitForm();
        await waitForPromises();
        await nextTick();
      });

      it('calls the mutation passing the spentAt field set to null', () => {
        expect(resolvedMutationWithoutErrorsMock).toHaveBeenCalledWith({
          input: {
            timeSpent,
            spentAt: null,
            summary: '',
            issuableId: convertToGraphQLId(TYPENAME_ISSUE, '1'),
          },
        });
      });
    });

    describe.each`
      issuableType       | typeConstant
      ${'issue'}         | ${TYPENAME_ISSUE}
      ${'merge_request'} | ${TYPENAME_MERGE_REQUEST}
    `(
      'when the form is submitted and issuable type is $issuableType',
      ({ issuableType, typeConstant }) => {
        let timeSpent;
        let summary;

        beforeEach(async () => {
          timeSpent = '2d';
          const spentAt = newDate('2022-11-20T00:00:00+0000');
          summary = 'Example';

          mountComponent({ providedProps: { issuableType } });
          await findGlFormInput().vm.$emit('input', timeSpent);
          await findGlDatepicker().vm.$emit('input', spentAt);
          await findGlFormTextarea().vm.$emit('input', summary);

          submitForm();

          await waitForPromises();
        });

        it('calls the mutation with all the fields', () => {
          expect(rejectedMutationMock).toHaveBeenCalledWith({
            input: {
              timeSpent,
              spentAt: '2022-11-20T12:00:00Z',
              summary,
              issuableId: convertToGraphQLId(typeConstant, '1'),
            },
          });
        });
      },
    );
  });

  describe('alert', () => {
    it('is hidden by default', () => {
      mountComponent();

      expect(findAlert().exists()).toBe(false);
    });

    it('shows an error if the submission fails with a handled error', async () => {
      mountComponent({}, resolvedMutationWithErrorsMock);
      await findGlFormInput().vm.$emit('input', '2d');

      submitForm();

      await waitForPromises();

      expect(findAlert().exists()).toBe(true);
      expect(findAlert().text()).toBe(mockMutationErrorMessage);
    });

    it('shows an error if the submission fails with an unhandled error', async () => {
      mountComponent();
      await findGlFormInput().vm.$emit('input', '2d');

      submitForm();

      await waitForPromises();

      expect(findAlert().exists()).toBe(true);
      expect(findAlert().text()).toBe('An error occurred while saving the time entry.');
    });
  });

  describe('docs link message', () => {
    it('is present', () => {
      mountComponent();

      expect(findDocsLink().text()).toBe('How do I track and estimate time?');
      expect(findDocsLink().attributes('href')).toBe('/help/user/project/time_tracking.md');
    });
  });

  describe('summary character count', () => {
    it('renders the character count component', () => {
      mountComponent();

      expect(findGlFormCharacterCount().exists()).toBe(true);
    });

    it('passes the correct limit to the character count component', () => {
      mountComponent();

      expect(findGlFormCharacterCount().props('limit')).toBe(SUMMARY_MAX_LENGTH);
    });

    it('passes the current summary value to the character count component', async () => {
      mountComponent();

      const summary = 'Test summary';
      await findGlFormTextarea().vm.$emit('input', summary);

      expect(findGlFormCharacterCount().props('value')).toBe(summary);
    });

    it('enforces the maxlength on the summary textarea', () => {
      mountComponent();

      expect(findGlFormTextarea().attributes('maxlength')).toBe(String(SUMMARY_MAX_LENGTH));
    });
  });

  describe('form state preservation on error', () => {
    describe('when the mutation returns an error', () => {
      let summary;

      beforeEach(async () => {
        summary = 'My time entry summary';
        mountComponent({}, resolvedMutationWithErrorsMock);
        await findGlFormInput().vm.$emit('input', '2d');
        await findGlFormTextarea().vm.$emit('input', summary);
        submitForm();
        await waitForPromises();
      });

      it('preserves the summary value', () => {
        expect(findGlFormTextarea().props('value')).toBe(summary);
      });
    });

    describe('when the mutation is rejected', () => {
      let summary;

      beforeEach(async () => {
        summary = 'My time entry summary';
        mountComponent();
        await findGlFormInput().vm.$emit('input', '2d');
        await findGlFormTextarea().vm.$emit('input', summary);
        submitForm();
        await waitForPromises();
      });

      it('preserves the summary value', () => {
        expect(findGlFormTextarea().props('value')).toBe(summary);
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

      expect(wrapper.text()).toContain(`Track time spent on this ${typeDescription}.`);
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

      expect(wrapper.text()).toContain(`Track time spent on this ${typeDescription}.`);
    });
  });

  describe('with work item task', () => {
    beforeEach(() => {
      mountComponent({
        props: { workItemId: 'gid://gitlab/WorkItem/1', workItemType: 'Task' },
        providedProps: { issuableType: null },
      });
    });

    describe('when adding time entry without a spent at date', () => {
      beforeEach(async () => {
        findGlFormInput().vm.$emit('input', '2d');
        submitForm();
        await waitForPromises();
      });

      it('calls mutation to update work item', () => {
        expect(updateWorkItemTimeTrackingMutationHandler).toHaveBeenCalledWith({
          input: {
            id: 'gid://gitlab/WorkItem/1',
            timeTrackingWidget: {
              timelog: {
                spentAt: null,
                summary: '',
                timeSpent: '2d',
              },
            },
          },
        });
      });
    });

    describe('when adding time entry with a spent at date', () => {
      beforeEach(async () => {
        findGlFormInput().vm.$emit('input', '2d');
        findGlDatepicker().vm.$emit('input', newDate('2020-07-06T00:00:00.000'));
        submitForm();
        await waitForPromises();
      });

      it('calls mutation to update work item', () => {
        expect(updateWorkItemTimeTrackingMutationHandler).toHaveBeenCalledWith({
          input: {
            id: 'gid://gitlab/WorkItem/1',
            timeTrackingWidget: {
              timelog: {
                spentAt: '2020-07-06T12:00:00Z',
                summary: '',
                timeSpent: '2d',
              },
            },
          },
        });
      });
    });
  });
});
