import { isPlainObject } from 'lodash-es';
import { TYPENAME_USER } from '~/graphql_shared/constants';
import { convertToGraphQLId } from '~/graphql_shared/utils';
import { MEMBERS_ACTION_LIMIT } from '../../components/member_access/constants';
import { CLAUDE_MEMBERS_STORAGE_KEY } from './resolvers';

const readStored = () => {
  try {
    const stored = JSON.parse(localStorage.getItem(CLAUDE_MEMBERS_STORAGE_KEY));

    return isPlainObject(stored) ? stored : {};
  } catch {
    return {};
  }
};

const readDisabledIds = (stored, groupPath) => {
  const disabledIds = stored[groupPath]?.disabledIds;

  return Array.isArray(disabledIds) ? disabledIds : [];
};

const writeDisabledIds = (stored, groupPath, disabledIds) => {
  const group = isPlainObject(stored[groupPath]) ? stored[groupPath] : {};

  localStorage.setItem(
    CLAUDE_MEMBERS_STORAGE_KEY,
    JSON.stringify({ ...stored, [groupPath]: { ...group, disabledIds } }),
  );
};

const payload = (typename, users, errors = []) => ({
  __typename: typename,
  users: users && users.map((id) => ({ __typename: 'UserCore', id })),
  errors,
});

// Keeps each group's disabled members in the browser so the actions can be built before the
// backend exists. A call that is refused changes nothing.
// @todo Use the connector's mutations instead once they exist:
//   https://gitlab.com/gitlab-org/gitlab/-/work_items/635722
export const memberActionResolvers = {
  Mutation: {
    claudeMembersDisable: (_, { groupPath, userIds }) => {
      const typename = 'ClaudeMembersDisablePayload';

      if (userIds.length > MEMBERS_ACTION_LIMIT) {
        return payload(typename, null, ['too_many']);
      }
      if (userIds.includes(convertToGraphQLId(TYPENAME_USER, window.gon?.current_user_id))) {
        return payload(typename, null, ['own_access']);
      }

      const stored = readStored();
      const disabledIds = readDisabledIds(stored, groupPath);
      const changed = [...new Set(userIds)].filter((id) => !disabledIds.includes(id));

      writeDisabledIds(stored, groupPath, [...disabledIds, ...changed]);

      return payload(typename, changed);
    },
    claudeMembersEnable: (_, { groupPath, userIds }) => {
      const typename = 'ClaudeMembersEnablePayload';

      if (userIds.length > MEMBERS_ACTION_LIMIT) {
        return payload(typename, null, ['too_many']);
      }

      const stored = readStored();
      const disabledIds = readDisabledIds(stored, groupPath);
      const changed = [...new Set(userIds)].filter((id) => disabledIds.includes(id));

      writeDisabledIds(
        stored,
        groupPath,
        disabledIds.filter((id) => !changed.includes(id)),
      );

      return payload(typename, changed);
    },
  },
};
