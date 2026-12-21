export const mockGroups = [
  {
    id: 'gid://glab/Group/1',
    fullName: 'Flight',
    fullPath: 'flight',
    description: 'Flight',
    avatarUrl: null,
    webUrl: 'http://gdko.test/flight',
    __typename: 'Group',
  },
  {
    id: 'gid://glab/Group/2',
    fullName: 'Space',
    fullPath: 'space',
    description: null,
    avatarUrl: '/a.png',
    webUrl: 'http://gdko.test/space',
    __typename: 'Group',
  },
  {
    id: 'gid://glab/Group/3',
    fullName: 'Sunny',
    fullPath: 'sunny',
    description: null,
    avatarUrl: '/avatar.png',
    webUrl: 'http://gdko.test/sunny',
    __typename: 'Group',
  },
];

export const mockGroupsResponse = {
  data: {
    organization: {
      id: 'gid://gitlab/Organizations::Organization/1',
      groups: {
        nodes: mockGroups,
        pageInfo: {
          hasNextPage: false,
          hasPreviousPage: false,
          startCursor: null,
          endCursor: null,
          __typename: 'PageInfo',
        },
        __typename: 'GroupConnection',
      },
      __typename: 'Organization',
    },
  },
};

const mockGroupsPage2 = [
  {
    id: 'gid://glab/Group/4',
    fullName: 'Comet',
    fullPath: 'comet',
    description: null,
    avatarUrl: null,
    webUrl: 'http://gdko.test/comet',
    __typename: 'Group',
  },
  {
    id: 'gid://glab/Group/5',
    fullName: 'Nova',
    fullPath: 'nova',
    description: null,
    avatarUrl: null,
    webUrl: 'http://gdko.test/nova',
    __typename: 'Group',
  },
  {
    id: 'gid://glab/Group/6',
    fullName: 'Orbit',
    fullPath: 'orbit',
    description: null,
    avatarUrl: null,
    webUrl: 'http://gdko.test/orbit',
    __typename: 'Group',
  },
];

export const mockGroupsPage1Response = {
  data: {
    organization: {
      id: 'gid://gitlab/Organizations::Organization/1',
      groups: {
        nodes: mockGroups,
        pageInfo: {
          hasNextPage: true,
          hasPreviousPage: false,
          startCursor: null,
          endCursor: 'page-1-end-cursor',
          __typename: 'PageInfo',
        },
        __typename: 'GroupConnection',
      },
      __typename: 'Organization',
    },
  },
};

export const mockGroupsPage2Response = {
  data: {
    organization: {
      id: 'gid://gitlab/Organizations::Organization/1',
      groups: {
        nodes: mockGroupsPage2,
        pageInfo: {
          hasNextPage: false,
          hasPreviousPage: true,
          startCursor: 'page-2-start-cursor',
          endCursor: 'page-2-end-cursor',
          __typename: 'PageInfo',
        },
        __typename: 'GroupConnection',
      },
      __typename: 'Organization',
    },
  },
};

export const emptyGroupsResponse = {
  data: {
    organization: {
      id: 'gid://gitlab/Organizations::Organization/1',
      groups: {
        nodes: [],
        pageInfo: {
          hasNextPage: false,
          hasPreviousPage: false,
          startCursor: null,
          endCursor: null,
          __typename: 'PageInfo',
        },
        __typename: 'GroupConnection',
      },
      __typename: 'Organization',
    },
  },
};

export const mockOfflineExports = [
  {
    id: 1,
    status: 'finished',
    bucket: 'gitlab-exports',
    export_prefix: '2026-09-11_10-00-00_export_ab12cd34',
    created_at: '2026-09-11T10:00:00.000Z',
    has_failures: false,
  },
  {
    id: 2,
    status: 'created',
    bucket: 'gitlab-exports-two',
    export_prefix: '2026-09-10_09-00-00_export_ef56gh78',
    created_at: '2026-09-10T09:00:00.000Z',
    has_failures: false,
  },
];

export const mockOfflineImports = [
  {
    id: 1,
    status: 'finished',
    bucket: 'gitlab-exports',
    export_prefix: '2026-09-11_10-00-00_export_ab12cd34',
    created_at: '2026-09-11T10:00:00.000Z',
    has_failures: false,
  },
  {
    id: 2,
    status: 'timeout',
    bucket: 'gitlab-exports-two',
    export_prefix: '2026-09-10_09-00-00_export_ef56gh78',
    created_at: '2026-09-10T09:00:00.000Z',
    has_failures: false,
  },
  {
    id: 3,
    status: 'finished',
    bucket: 'gitlab-exports',
    export_prefix: '2026-09-09_08-00-00_export_ij90kl12',
    created_at: '2026-09-09T08:00:00.000Z',
    has_failures: true,
  },
];
