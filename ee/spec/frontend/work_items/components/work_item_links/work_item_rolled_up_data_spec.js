import Vue from 'vue';
import { GlIcon, GlTooltip } from '@gitlab/ui';
import VueApollo from 'vue-apollo';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import WorkItemRolledUpData from '~/work_items/components/work_item_links/work_item_rolled_up_data.vue';
import WorkItemRolledUpHealthStatus from 'ee/work_items/components/work_item_links/work_item_rolled_up_health_status.vue';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import workItemByIidQuery from '~/work_items/graphql/work_item_by_iid.query.graphql';
import { workItemByIidResponseFactory, mockRolledUpHealthStatus } from '../../mock_data';

Vue.use(VueApollo);

describe('WorkItemRolledUpData', () => {
  let wrapper;

  const findRolledUpWeight = () => wrapper.findByTestId('work-item-rollup-weight');
  const findRolledUpWeightValue = () => wrapper.findByTestId('work-item-weight-value');
  const findRolledUpWeightCompletedLabel = () => wrapper.findByTestId('weight-completed-label');
  const findRolledUpProgress = () => wrapper.findByTestId('work-item-rollup-progress');
  const findRolledUpProgressValue = () => wrapper.findByTestId('work-item-progress-value');
  const findWorkItemRolledUpHealthStatus = () =>
    wrapper.findComponent(WorkItemRolledUpHealthStatus);

  const workItemQueryResponse = workItemByIidResponseFactory({
    canUpdate: true,
    canDelete: true,
  });
  const workItemSuccessQueryHandler = jest.fn().mockResolvedValue(workItemQueryResponse);

  const createComponent = ({
    workItemIid = '2',
    workItemQueryHandler = workItemSuccessQueryHandler,
    rolledUpHealthStatus = mockRolledUpHealthStatus,
  } = {}) => {
    wrapper = shallowMountExtended(WorkItemRolledUpData, {
      propsData: {
        rolledUpCountsByType: [],
        fullPath: 'test/project',
        workItemIid,
        rolledUpHealthStatus,
      },
      apolloProvider: createMockApollo([[workItemByIidQuery, workItemQueryHandler]]),
    });
  };

  describe('rolled up weight', () => {
    describe.each`
      rolledUpWeight | rollUpWeightVisible
      ${0}           | ${true}
      ${null}        | ${false}
      ${10}          | ${true}
    `('when rolledUpWeight is $rolledUpWeight', ({ rollUpWeightVisible, rolledUpWeight }) => {
      beforeEach(async () => {
        const workItemResponse = workItemByIidResponseFactory({
          canUpdate: true,
          rolledUpWeight,
        });
        createComponent({
          workItemQueryHandler: jest.fn().mockResolvedValue(workItemResponse),
        });

        await waitForPromises();
      });

      it('shows the rolled up weight if it is set', () => {
        expect(findRolledUpWeight().exists()).toBe(rollUpWeightVisible);
      });
    });

    describe('when rolledUpWeight is visible', () => {
      beforeEach(async () => {
        const workItemResponse = workItemByIidResponseFactory({
          canUpdate: true,
          rolledUpWeight: 10,
        });
        createComponent({ workItemQueryHandler: jest.fn().mockResolvedValue(workItemResponse) });
        await waitForPromises();
      });

      it('should show the correct value', () => {
        expect(findRolledUpWeight().exists()).toBe(true);
        expect(findRolledUpWeight().findComponent(GlIcon).props('name')).toBe('weight');
        expect(findRolledUpWeightValue().text()).toBe('10');
      });
    });

    describe('tooltip text', () => {
      const workItemResponse = workItemByIidResponseFactory({
        canUpdate: true,
        rolledUpWeight: 10,
      });

      it('renders weight and completed weight tooltips', async () => {
        createComponent({
          workItemQueryHandler: jest.fn().mockResolvedValue(workItemResponse),
        });

        await waitForPromises();

        expect(findRolledUpWeight().exists()).toBe(true);
        expect(findRolledUpWeight().findComponent(GlTooltip).text()).toBe('Weight');
        expect(findRolledUpWeightCompletedLabel().text()).toBe('weight completed');
      });
    });
  });

  describe('rolled up progress', () => {
    describe('when rolled up weight is null', () => {
      beforeEach(async () => {
        const workItemResponse = workItemByIidResponseFactory({
          canUpdate: true,
          rolledUpWeight: null,
        });
        createComponent({ workItemQueryHandler: jest.fn().mockResolvedValue(workItemResponse) });
        await waitForPromises();
      });

      it('should not show the rolled up progress', () => {
        expect(findRolledUpProgress().exists()).toBe(false);
        expect(findRolledUpProgressValue().exists()).toBe(false);
      });
    });

    describe('when rolledUpWeight and rolledUpCompletedWeight exist', () => {
      beforeEach(async () => {
        const workItemResponse = workItemByIidResponseFactory({
          canUpdate: true,
          rolledUpWeight: 12,
          rolledUpCompletedWeight: 5,
        });
        createComponent({ workItemQueryHandler: jest.fn().mockResolvedValue(workItemResponse) });
        await waitForPromises();
      });

      it('should show the correct value', () => {
        expect(findRolledUpProgress().exists()).toBe(true);
        expect(findRolledUpProgress().findComponent(GlIcon).props('name')).toBe('progress');
        expect(findRolledUpProgressValue().text()).toBe('42%');
      });
    });
  });

  it('rolled up health status', async () => {
    createComponent();

    await waitForPromises();

    expect(findWorkItemRolledUpHealthStatus().exists()).toBe(true);
  });

  describe('when the query is not successful', () => {
    beforeEach(async () => {
      const errorHandler = jest.fn().mockRejectedValue('Oops');
      createComponent({ workItemQueryHandler: errorHandler });
      await waitForPromises();
    });

    it('emits an error', () => {
      expect(wrapper.emitted('error')).toHaveLength(1);
    });
  });
});
