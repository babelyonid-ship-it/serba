import { GlDisclosureDropdown, GlTooltip } from '@gitlab/ui';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import BoardOptions from '~/boards/components/board_options.vue';
import ToggleEpicsSwimlanes from 'ee_component/boards/components/toggle_epics_swimlanes.vue';

import isShowingLabelsQuery from '~/graphql_shared/client/is_showing_labels.query.graphql';
import waitForPromises from 'helpers/wait_for_promises';

describe('BoardOptions component', () => {
  let wrapper;

  beforeEach(() => {
    wrapper = shallowMountExtended(BoardOptions, {
      propsData: {
        showEpicLaneOption: true,
      },
    });
  });

  it('renders a GlDisclosureDropdown', () => {
    expect(wrapper.findComponent(GlDisclosureDropdown).exists()).toBe(true);
  });

  it('attaches the tooltip to the dropdown toggle only', () => {
    const toggleId = wrapper.findComponent(GlDisclosureDropdown).props('toggleId');

    expect(toggleId).toMatch(/^board-options-toggle-/);
    expect(wrapper.findComponent(GlTooltip).attributes('target')).toBe(toggleId);
  });

  describe.each`
    event       | action
    ${'shown'}  | ${'opens'}
    ${'hidden'} | ${'closes'}
  `('when the dropdown $action', ({ event }) => {
    let closeTooltip;

    beforeEach(() => {
      closeTooltip = jest.fn();
      wrapper = shallowMountExtended(BoardOptions, {
        stubs: { GlTooltip: stubComponent(GlTooltip, { methods: { close: closeTooltip } }) },
      });
      wrapper.findComponent(GlDisclosureDropdown).vm.$emit(event);
    });

    it('closes the tooltip', () => {
      expect(closeTooltip).toHaveBeenCalledTimes(1);
    });
  });

  describe('Labels options', () => {
    Vue.use(VueApollo);

    const mockSetIsShowingLabelsResolver = jest.fn();

    const { apolloProvider: mockApollo } = createControlledMockApollo([], {
      Mutation: { setIsShowingLabels: mockSetIsShowingLabelsResolver },
    });

    beforeEach(() => {
      mockApollo.clients.defaultClient.cache.writeQuery({
        query: isShowingLabelsQuery,
        data: {
          isShowingLabels: true,
        },
      });
      wrapper = shallowMountExtended(BoardOptions, {
        apolloProvider: mockApollo,
      });
    });

    it('renders toggle to show or hide labels', () => {
      expect(wrapper.findByTestId('show-labels-toggle').exists()).toBe(true);
    });
    describe('when toggled', () => {
      beforeEach(async () => {
        const labelToggleDropdownItem = wrapper.findComponentByTestId('show-labels-toggle-item');
        labelToggleDropdownItem.vm.$emit('action');
        await waitForPromises();
      });

      it('sets isShowingLabels', () => {
        expect(mockSetIsShowingLabelsResolver).toHaveBeenCalledWith(
          {},
          {
            isShowingLabels: false,
          },
          expect.anything(),
          expect.anything(),
        );
      });
    });
  });

  describe('Epic swimlanes options', () => {
    describe.each`
      shows                | expected
      ${'renders'}         | ${true}
      ${'does not render'} | ${false}
    `('when showEpicLaneOption is $expected', ({ shows, expected }) => {
      beforeEach(() => {
        wrapper = shallowMountExtended(BoardOptions, {
          propsData: {
            showEpicLaneOption: expected,
          },
          stubs: {
            ToggleEpicsSwimlanes,
          },
        });
      });

      it(`${shows} ToggleEpicsSwimlanes component`, () => {
        expect(wrapper.findComponent(ToggleEpicsSwimlanes).exists()).toBe(expected);
      });
    });

    describe('when toggled', () => {
      beforeEach(() => {
        wrapper.findComponentByTestId('epic-swimlanes-toggle-item').vm.$emit('action');
      });

      it('emits toggle-swimlanes', () => {
        expect(wrapper.emitted('toggle-swimlanes')).toHaveLength(1);
      });
    });
  });
});
