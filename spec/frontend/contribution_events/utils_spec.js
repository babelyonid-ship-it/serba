import {
  TARGET_TYPE_MILESTONE,
  WORK_ITEM_ISSUE_TYPE_TASK,
  VARIANT_AVATAR,
  VARIANT_DEFAULT,
} from '~/contribution_events/constants';
import { getValueByEventTarget, isValidVariant } from '~/contribution_events/utils';
import { eventMilestoneCreated, eventTaskCreated } from './utils';

describe('getValueByEventTarget', () => {
  const milestoneValue = 'milestone';
  const taskValue = 'task';
  const fallbackValue = 'fallback';

  const map = {
    [TARGET_TYPE_MILESTONE]: milestoneValue,
    [WORK_ITEM_ISSUE_TYPE_TASK]: taskValue,
    fallback: fallbackValue,
  };

  describe.each`
    event                                       | expected
    ${eventMilestoneCreated()}                  | ${milestoneValue}
    ${eventTaskCreated()}                       | ${taskValue}
    ${{ target: { type: 'unsupported type' } }} | ${fallbackValue}
  `('when event is $event', ({ event, expected }) => {
    it(`returns ${expected}`, () => {
      expect(getValueByEventTarget(map, event)).toBe(expected);
    });
  });
});

describe('isValidVariant', () => {
  describe.each`
    variant            | expected
    ${VARIANT_AVATAR}  | ${true}
    ${VARIANT_DEFAULT} | ${true}
    ${'invalid'}       | ${false}
    ${''}              | ${false}
  `('when variant is $variant', ({ variant, expected }) => {
    it(`returns ${expected}`, () => {
      expect(isValidVariant(variant)).toBe(expected);
    });
  });
});
