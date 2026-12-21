import { GlBadge, GlIcon } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import {
  TYPE_ISSUE,
  TYPE_EPIC,
  TYPE_TEST_CASE,
  NAMESPACE_GROUP,
  NAMESPACE_PROJECT,
} from '~/issues/constants';

import ConfidentialityBadge from '~/vue_shared/components/confidentiality_badge.vue';

const createComponent = ({
  workspaceType = NAMESPACE_PROJECT,
  issuableType = TYPE_ISSUE,
  hideTextInSmallScreens = false,
} = {}) =>
  shallowMountExtended(ConfidentialityBadge, {
    propsData: {
      workspaceType,
      issuableType,
      hideTextInSmallScreens,
    },
  });

describe('ConfidentialityBadge', () => {
  let wrapper;

  beforeEach(() => {
    wrapper = createComponent();
  });

  const findConfidentialityBadgeText = () => wrapper.findByTestId('confidential-badge-text');
  const findBadge = () => wrapper.findComponent(GlBadge);
  const findBadgeIcon = () => wrapper.findComponent(GlIcon);

  describe.each`
    workspaceType        | issuableType      | expectedTooltip
    ${NAMESPACE_PROJECT} | ${TYPE_ISSUE}     | ${'Only project members with at least the Planner role, the author, and assignees can view or be notified about this issue.'}
    ${NAMESPACE_PROJECT} | ${'Issue'}        | ${'Only project members with at least the Planner role, the author, and assignees can view or be notified about this issue.'}
    ${NAMESPACE_PROJECT} | ${TYPE_TEST_CASE} | ${'Only project members with at least the Planner role can view or be notified about this test case.'}
    ${NAMESPACE_PROJECT} | ${'Test Case'}    | ${'Only project members with at least the Planner role can view or be notified about this test case.'}
    ${NAMESPACE_PROJECT} | ${'Key Result'}   | ${'Only project members with at least the Planner role can view or be notified about this key result.'}
    ${NAMESPACE_PROJECT} | ${'incident'}     | ${'Only project members with at least the Planner role can view or be notified about this incident.'}
    ${NAMESPACE_PROJECT} | ${'ticket'}       | ${'Only project members with at least the Planner role can view or be notified about this ticket.'}
    ${NAMESPACE_PROJECT} | ${'TEST_CASE'}    | ${'Only project members with at least the Planner role can view or be notified about this test case.'}
    ${NAMESPACE_PROJECT} | ${TYPE_EPIC}      | ${'Only project members with at least the Planner role can view or be notified about this epic.'}
    ${NAMESPACE_PROJECT} | ${'objective'}    | ${'Only project members with at least the Planner role can view or be notified about this objective.'}
    ${NAMESPACE_PROJECT} | ${'requirement'}  | ${'Only project members with at least the Planner role can view or be notified about this requirement.'}
    ${NAMESPACE_PROJECT} | ${'Task'}         | ${'Only project members with at least the Planner role can view or be notified about this task.'}
    ${NAMESPACE_PROJECT} | ${'Unknown'}      | ${'Only project members with at least the Planner role can view or be notified about this item.'}
    ${NAMESPACE_PROJECT} | ${'Constructor'}  | ${'Only project members with at least the Planner role can view or be notified about this item.'}
    ${NAMESPACE_GROUP}   | ${TYPE_EPIC}      | ${'Only group members with at least the Planner role can view or be notified about this epic.'}
    ${NAMESPACE_GROUP}   | ${TYPE_ISSUE}     | ${'Only group members with at least the Planner role, the author, and assignees can view or be notified about this issue.'}
    ${NAMESPACE_GROUP}   | ${'Unknown'}      | ${'Only group members with at least the Planner role can view or be notified about this item.'}
  `(
    'when workspaceType is $workspaceType and issuableType is $issuableType',
    ({ workspaceType, issuableType, expectedTooltip }) => {
      beforeEach(() => {
        wrapper = createComponent({
          workspaceType,
          issuableType,
        });
      });

      it('should render gl-badge with correct tooltip', () => {
        expect(findBadgeIcon().props('name')).toBe('eye-slash');
        expect(findBadge().props()).toMatchObject({
          variant: 'warning',
        });
        expect(findBadge().attributes('title')).toBe(expectedTooltip);
        expect(findBadge().text()).toBe('Confidential');
      });
    },
  );

  describe('hideTextInSmallScreens', () => {
    describe('when `hideTextInSmallScreens` is false', () => {
      beforeEach(() => {
        wrapper = createComponent({ hideTextInSmallScreens: false });
      });

      it('does not have `gl-sr-only` and `@sm/panel:gl-not-sr-only`', () => {
        expect(findConfidentialityBadgeText().classes()).not.toContain('gl-sr-only');
        expect(findConfidentialityBadgeText().classes()).not.toContain('@sm/panel:gl-not-sr-only');
      });
    });

    describe('when `hideTextInSmallScreens` is true', () => {
      beforeEach(() => {
        wrapper = createComponent({ hideTextInSmallScreens: true });
      });

      it('has `gl-sr-only` and `@sm/panel:gl-not-sr-only`', () => {
        expect(findConfidentialityBadgeText().classes()).toContain('gl-sr-only');
        expect(findConfidentialityBadgeText().classes()).toContain('@sm/panel:gl-not-sr-only');
      });
    });
  });
});
