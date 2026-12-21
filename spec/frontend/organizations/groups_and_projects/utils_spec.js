import {
  SORT_ITEM_NAME,
  SORT_ITEM_CREATED_AT,
  SORT_ITEM_UPDATED_AT,
  SORT_DIRECTION_DESC,
  SORT_DIRECTION_ASC,
} from '~/organizations/shared/constants';
import {
  userPreferenceSortName,
  userPreferenceSortDirection,
} from '~/organizations/groups_and_projects/utils';

describe('userPreferenceSortName', () => {
  describe.each`
    userPreferenceSort    | expected
    ${null}               | ${SORT_ITEM_NAME.value}
    ${'unsupported_sort'} | ${SORT_ITEM_NAME.value}
    ${'name_asc'}         | ${SORT_ITEM_NAME.value}
    ${'name_desc'}        | ${SORT_ITEM_NAME.value}
    ${'created_asc'}      | ${SORT_ITEM_CREATED_AT.value}
    ${'created_desc'}     | ${SORT_ITEM_CREATED_AT.value}
    ${'updated_asc'}      | ${SORT_ITEM_UPDATED_AT.value}
    ${'updated_desc'}     | ${SORT_ITEM_UPDATED_AT.value}
  `(
    'when userPreferenceSort argument is $userPreferenceSort',
    ({ userPreferenceSort, expected }) => {
      it(`returns ${expected}`, () => {
        expect(userPreferenceSortName(userPreferenceSort)).toBe(expected);
      });
    },
  );
});

describe('userPreferenceSortDirection', () => {
  describe.each`
    userPreferenceSort    | expected
    ${null}               | ${SORT_DIRECTION_ASC}
    ${'unsupported_sort'} | ${SORT_DIRECTION_ASC}
    ${'name_asc'}         | ${SORT_DIRECTION_ASC}
    ${'name_desc'}        | ${SORT_DIRECTION_DESC}
  `(
    'when userPreferenceSort argument is $userPreferenceSort',
    ({ userPreferenceSort, expected }) => {
      it(`returns ${expected}`, () => {
        expect(userPreferenceSortDirection(userPreferenceSort)).toBe(expected);
      });
    },
  );
});
