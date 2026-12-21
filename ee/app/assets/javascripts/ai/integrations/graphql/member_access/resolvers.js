import { isPlainObject } from 'lodash-es';
import { TYPENAME_USER } from '~/graphql_shared/constants';
import { convertToGraphQLId } from '~/graphql_shared/utils';
import {
  MEMBER_ACCESS_DISABLED,
  MEMBER_ACCESS_ENABLED,
  MEMBER_CONNECTION_LABELS,
  MEMBER_CONNECTION_NOT_CONNECTED,
  MEMBER_SORT_NAME_DESC,
} from '../../components/member_access/constants';

export const CLAUDE_MEMBERS_STORAGE_KEY = 'ai_claude_members';

const readStoredGroup = (fullPath) => {
  try {
    return JSON.parse(localStorage.getItem(CLAUDE_MEMBERS_STORAGE_KEY))?.[fullPath] ?? {};
  } catch {
    return {};
  }
};

const isText = (value) => typeof value === 'string' && value !== '';

const currentUser = () => ({
  id: convertToGraphQLId(TYPENAME_USER, window.gon?.current_user_id),
  name: window.gon?.current_user_fullname ?? '',
  username: window.gon?.current_username ?? '',
  avatarUrl: window.gon?.current_user_avatar_url ?? null,
  webPath: `/${window.gon?.current_username ?? ''}`,
  connection: MEMBER_CONNECTION_NOT_CONNECTED,
});

const readMembers = (group) => {
  const members = Array.isArray(group.members)
    ? group.members.filter(
        (member) =>
          isPlainObject(member) &&
          [member.id, member.name, member.username].every((value) => isText(value)),
      )
    : [];

  return members.length ? members : [currentUser()];
};

const toNode = (member, disabledIds) => ({
  __typename: 'AiConnectorUser',
  access: disabledIds.includes(member.id) ? MEMBER_ACCESS_DISABLED : MEMBER_ACCESS_ENABLED,
  connection: Object.hasOwn(MEMBER_CONNECTION_LABELS, member.connection)
    ? member.connection
    : MEMBER_CONNECTION_NOT_CONNECTED,
  user: {
    __typename: 'UserCore',
    id: member.id,
    name: member.name,
    username: member.username,
    avatarUrl: isText(member.avatarUrl) ? member.avatarUrl : null,
    webPath: isText(member.webPath) ? member.webPath : `/${member.username}`,
  },
});

const matchesSearch = ({ user }, search) => {
  const term = (search ?? '').trim().toLowerCase();

  return (
    !term || user.name.toLowerCase().includes(term) || user.username.toLowerCase().includes(term)
  );
};

// A cursor is the position of a row in the filtered and sorted list.
const pageBounds = ({ first, last, after, before }, total) => {
  if (before !== null && before !== undefined) {
    const end = Math.min(Number(before), total);

    return [Math.max(end - (last ?? total), 0), end];
  }

  const start = after === null || after === undefined ? 0 : Number(after) + 1;

  return [start, Math.min(start + (first ?? total), total)];
};

// Keeps each group's members in the browser so the list can be built before the backend exists.
// @todo Use the connector's members field instead once it exists:
//   https://gitlab.com/gitlab-org/gitlab/-/work_items/635722
export const membersResolvers = {
  Query: {
    claudeMembers: (_, { fullPath, search, access, connection, sort, ...page }) => {
      const group = readStoredGroup(fullPath);
      const disabledIds = Array.isArray(group.disabledIds) ? group.disabledIds : [];
      const direction = sort === MEMBER_SORT_NAME_DESC ? -1 : 1;

      const nodes = readMembers(group)
        .map((member) => toNode(member, disabledIds))
        .filter((node) => matchesSearch(node, search))
        .filter((node) => !access || node.access === access)
        .filter((node) => !connection || node.connection === connection)
        .sort((a, b) => direction * a.user.name.localeCompare(b.user.name));

      const [start, end] = pageBounds(page, nodes.length);

      return {
        __typename: 'AiConnectorUserConnection',
        nodes: nodes.slice(start, end),
        pageInfo: {
          __typename: 'PageInfo',
          hasPreviousPage: start > 0,
          hasNextPage: end < nodes.length,
          startCursor: end > start ? String(start) : null,
          endCursor: end > start ? String(end - 1) : null,
        },
      };
    },
  },
};
