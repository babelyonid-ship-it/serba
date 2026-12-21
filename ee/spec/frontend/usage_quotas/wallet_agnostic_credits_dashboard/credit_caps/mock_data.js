const buildBudgetCaps = (fields) => ({
  __typename: 'GitlabSubscriptionBudgetCaps',
  ...fields,
});

const buildSubscriptionUsage = (budgetCaps) => ({
  __typename: 'GitlabSubscriptionUsage',
  budgetCaps,
});

const buildCreditCapsResponse = (budgetCapsFields) => ({
  data: { subscriptionUsage: buildSubscriptionUsage(buildBudgetCaps(budgetCapsFields)) },
});

export const mockCreditCapsData = buildCreditCapsResponse({
  flatUserCap: 500,
  flatUserCapEnabled: true,
  dailyCap: null,
  dailyCapEnabled: false,
});

export const mockCreditCapsDataDisabled = buildCreditCapsResponse({
  flatUserCap: 500,
  flatUserCapEnabled: false,
  dailyCap: null,
  dailyCapEnabled: false,
});

export const mockCreditCapsNullCap = buildCreditCapsResponse({
  flatUserCap: null,
  flatUserCapEnabled: null,
  dailyCap: null,
  dailyCapEnabled: null,
});

export const mockCreditCapsDataZeroCap = buildCreditCapsResponse({
  flatUserCap: 0,
  flatUserCapEnabled: true,
  dailyCap: null,
  dailyCapEnabled: false,
});

export const mockCreditCapsBudgetCapsNull = {
  data: { subscriptionUsage: buildSubscriptionUsage(null) },
};

export const mockCreditCapsDataWithDailyCap = buildCreditCapsResponse({
  flatUserCap: 500,
  flatUserCapEnabled: true,
  dailyCap: 50,
  dailyCapEnabled: true,
});

export const mockCreditCapsDataDailyOnly = buildCreditCapsResponse({
  flatUserCap: null,
  flatUserCapEnabled: false,
  dailyCap: 50,
  dailyCapEnabled: true,
});

export const mockUpsertDailyCapSuccess = {
  data: {
    upsertFlatUserCap: {
      __typename: 'UpsertFlatUserCapPayload',
      flatUserCap: 500,
      flatUserCapEnabled: true,
      dailyCap: 40,
      dailyCapEnabled: false,
      errors: [],
    },
  },
};

export const mockUpsertFlatUserCapSuccess = {
  data: {
    upsertFlatUserCap: {
      __typename: 'UpsertFlatUserCapPayload',
      flatUserCap: 300,
      flatUserCapEnabled: false,
      dailyCap: null,
      dailyCapEnabled: false,
      errors: [],
    },
  },
};

export const mockUpsertFlatUserCapErrors = {
  data: {
    upsertFlatUserCap: {
      __typename: 'UpsertFlatUserCapPayload',
      flatUserCap: null,
      flatUserCapEnabled: null,
      dailyCap: null,
      dailyCapEnabled: null,
      errors: ['Something went wrong'],
    },
  },
};

export const mockUpsertFlatUserCapMultipleErrors = {
  data: {
    upsertFlatUserCap: {
      __typename: 'UpsertFlatUserCapPayload',
      flatUserCap: null,
      flatUserCapEnabled: null,
      dailyCap: null,
      dailyCapEnabled: null,
      errors: ['First error', 'Second error'],
    },
  },
};

export const mockUserOverride = {
  __typename: 'GitlabSubscriptionBudgetCapUserOverride',
  cap: 20,
  capEnabled: true,
  dailyCap: null,
  dailyCapEnabled: false,
  user: {
    __typename: 'User',
    id: 'gid://gitlab/User/1',
    name: 'Alice Smith',
    username: 'alice.smith',
    avatarUrl: 'https://www.gravatar.com/avatar/a1b2c3d4e5f6?s=80&d=identicon',
    webPath: '/alice.smith',
  },
};

const mockUserOverrideDisabled = {
  __typename: 'GitlabSubscriptionBudgetCapUserOverride',
  cap: 8,
  capEnabled: false,
  dailyCap: null,
  dailyCapEnabled: false,
  user: {
    __typename: 'User',
    id: 'gid://gitlab/User/2',
    name: 'Bob Jones',
    username: 'bob.jones',
    avatarUrl: 'https://www.gravatar.com/avatar/b2c3d4e5f6a1?s=80&d=identicon',
    webPath: '/bob.jones',
  },
};

const buildOverrideNode = ({ userId, name, username, avatarHash, cap, capEnabled }) => ({
  __typename: 'GitlabSubscriptionBudgetCapUserOverride',
  cap,
  capEnabled,
  dailyCap: null,
  dailyCapEnabled: false,
  user: {
    __typename: 'User',
    id: `gid://gitlab/User/${userId}`,
    name,
    username,
    avatarUrl: `https://www.gravatar.com/avatar/${avatarHash}?s=80&d=identicon`,
    webPath: `/${username}`,
  },
});

const mockUserOverrides20 = [
  buildOverrideNode({
    userId: 1,
    name: 'Alice Smith',
    username: 'alice.smith',
    avatarHash: 'a1b2c3d4e5f6',
    cap: 20,
    capEnabled: true,
  }),
  buildOverrideNode({
    userId: 2,
    name: 'Bob Jones',
    username: 'bob.jones',
    avatarHash: 'b2c3d4e5f6a1',
    cap: 8,
    capEnabled: false,
  }),
  buildOverrideNode({
    userId: 3,
    name: 'Carol White',
    username: 'carol.white',
    avatarHash: 'c3d4e5f6a1b2',
    cap: 15,
    capEnabled: true,
  }),
  buildOverrideNode({
    userId: 4,
    name: 'David Brown',
    username: 'david.brown',
    avatarHash: 'd4e5f6a1b2c3',
    cap: 5,
    capEnabled: false,
  }),
  buildOverrideNode({
    userId: 5,
    name: 'Eva Martinez',
    username: 'eva.martinez',
    avatarHash: 'e5f6a1b2c3d4',
    cap: 22,
    capEnabled: true,
  }),
  buildOverrideNode({
    userId: 6,
    name: 'Frank Lee',
    username: 'frank.lee',
    avatarHash: 'f6a1b2c3d4e5',
    cap: 10,
    capEnabled: true,
  }),
  buildOverrideNode({
    userId: 7,
    name: 'Grace Kim',
    username: 'grace.kim',
    avatarHash: 'a1b2c3d4e5f7',
    cap: 3,
    capEnabled: false,
  }),
  buildOverrideNode({
    userId: 8,
    name: 'Henry Chen',
    username: 'henry.chen',
    avatarHash: 'b2c3d4e5f6a8',
    cap: 18,
    capEnabled: true,
  }),
  buildOverrideNode({
    userId: 9,
    name: 'Irene Patel',
    username: 'irene.patel',
    avatarHash: 'c3d4e5f6a1b9',
    cap: 12,
    capEnabled: false,
  }),
  buildOverrideNode({
    userId: 10,
    name: 'James Wilson',
    username: 'james.wilson',
    avatarHash: 'd4e5f6a1b2ca',
    cap: 7,
    capEnabled: true,
  }),
  buildOverrideNode({
    userId: 11,
    name: 'Karen Davis',
    username: 'karen.davis',
    avatarHash: 'e5f6a1b2c3db',
    cap: 23,
    capEnabled: true,
  }),
  buildOverrideNode({
    userId: 12,
    name: 'Liam Taylor',
    username: 'liam.taylor',
    avatarHash: 'f6a1b2c3d4ec',
    cap: 4,
    capEnabled: false,
  }),
  buildOverrideNode({
    userId: 13,
    name: 'Mia Anderson',
    username: 'mia.anderson',
    avatarHash: 'a1b2c3d4e5fd',
    cap: 16,
    capEnabled: true,
  }),
  buildOverrideNode({
    userId: 14,
    name: 'Noah Thomas',
    username: 'noah.thomas',
    avatarHash: 'b2c3d4e5f6ae',
    cap: 9,
    capEnabled: false,
  }),
  buildOverrideNode({
    userId: 15,
    name: 'Olivia Jackson',
    username: 'olivia.jackson',
    avatarHash: 'c3d4e5f6a1bf',
    cap: 21,
    capEnabled: true,
  }),
  buildOverrideNode({
    userId: 16,
    name: 'Paul Harris',
    username: 'paul.harris',
    avatarHash: 'd4e5f6a1b2c0',
    cap: 6,
    capEnabled: true,
  }),
  buildOverrideNode({
    userId: 17,
    name: 'Quinn Martin',
    username: 'quinn.martin',
    avatarHash: 'e5f6a1b2c3d1',
    cap: 14,
    capEnabled: false,
  }),
  buildOverrideNode({
    userId: 18,
    name: 'Rachel Garcia',
    username: 'rachel.garcia',
    avatarHash: 'f6a1b2c3d4e2',
    cap: 11,
    capEnabled: true,
  }),
  buildOverrideNode({
    userId: 19,
    name: 'Samuel Robinson',
    username: 'samuel.robinson',
    avatarHash: 'a1b2c3d4e5f3',
    cap: 2,
    capEnabled: false,
  }),
  buildOverrideNode({
    userId: 20,
    name: 'Tara Lewis',
    username: 'tara.lewis',
    avatarHash: 'b2c3d4e5f6a4',
    cap: 19,
    capEnabled: true,
  }),
];

const buildUserOverridesResponse = ({
  nodes,
  hasNextPage = false,
  hasPreviousPage = false,
  startCursor = null,
  endCursor = null,
} = {}) => ({
  data: {
    subscriptionUsage: buildSubscriptionUsage(
      buildBudgetCaps({
        userOverrides: {
          __typename: 'GitlabSubscriptionBudgetCapUserOverrideConnection',
          nodes,
          pageInfo: {
            __typename: 'PageInfo',
            hasNextPage,
            hasPreviousPage,
            startCursor,
            endCursor,
          },
        },
      }),
    ),
  },
});

export const mockUserOverridesData = buildUserOverridesResponse({
  nodes: [mockUserOverride, mockUserOverrideDisabled],
});

// Alice has both caps. Bob has only a daily cap, which the API returns as `cap: 0, capEnabled: false`.
export const mockUserOverridesWithDailyData = buildUserOverridesResponse({
  nodes: [
    { ...mockUserOverride, dailyCap: 5, dailyCapEnabled: true },
    { ...mockUserOverrideDisabled, cap: 0, capEnabled: false, dailyCap: 10, dailyCapEnabled: true },
  ],
});

export const mockUpsertUserOverridesWithDailySuccess = {
  data: {
    upsertUserBudgetCapOverrides: {
      __typename: 'UpsertUserBudgetCapOverridesPayload',
      userOverrides: [
        {
          __typename: 'GitlabSubscriptionBudgetCapUserOverride',
          cap: 0,
          capEnabled: false,
          dailyCap: 12,
          dailyCapEnabled: true,
          user: { __typename: 'User', id: mockUserOverrideDisabled.user.id },
        },
      ],
      errors: [],
    },
  },
};

export const mockUserOverridesEmpty = buildUserOverridesResponse({ nodes: [] });

export const mockUserOverridesWithNullUser = buildUserOverridesResponse({
  nodes: [
    mockUserOverride,
    { cap: 5, capEnabled: true, dailyCap: null, dailyCapEnabled: false, user: null },
  ],
});

export const mockUserOverridesNullBudgetCaps = {
  data: { subscriptionUsage: buildSubscriptionUsage(null) },
};

export const mockUserOverridesPage1of2 = buildUserOverridesResponse({
  nodes: mockUserOverrides20.slice(0, 10),
  hasNextPage: true,
  endCursor: 'cursor-page-1',
});

export const mockUserOverridesPage2of2 = buildUserOverridesResponse({
  nodes: mockUserOverrides20.slice(10),
  hasNextPage: false,
  hasPreviousPage: true,
  startCursor: 'cursor-page-1',
  endCursor: null,
});

export const mockUpsertUserOverridesSuccess = {
  data: {
    upsertUserBudgetCapOverrides: {
      __typename: 'UpsertUserBudgetCapOverridesPayload',
      userOverrides: [
        {
          __typename: 'GitlabSubscriptionBudgetCapUserOverride',
          cap: mockUserOverride.cap,
          capEnabled: mockUserOverride.capEnabled,
          dailyCap: null,
          dailyCapEnabled: false,
          user: { __typename: 'User', id: mockUserOverride.user.id },
        },
      ],
      errors: [],
    },
  },
};

export const mockUpsertUserOverridesErrors = {
  data: {
    upsertUserBudgetCapOverrides: {
      __typename: 'UpsertUserBudgetCapOverridesPayload',
      userOverrides: null,
      errors: ['Something went wrong'],
    },
  },
};

export const mockUpsertUserOverridesMultipleErrors = {
  data: {
    upsertUserBudgetCapOverrides: {
      __typename: 'UpsertUserBudgetCapOverridesPayload',
      userOverrides: null,
      errors: ['First error', 'Second error'],
    },
  },
};

export const mockSpendProfile = {
  __typename: 'GitlabSubscriptionSpendProfile',
  id: 'spend-profile-1',
  name: 'Engineering',
  sharedCap: 1000,
  sharedCapEnabled: true,
  sharedCreditsUsed: 450,
  isDefault: false,
  membersCount: 12,
};

export const mockSpendProfileDefault = {
  __typename: 'GitlabSubscriptionSpendProfile',
  id: 'spend-profile-default',
  name: 'Default',
  sharedCap: null,
  sharedCapEnabled: false,
  sharedCreditsUsed: null,
  isDefault: true,
  membersCount: null,
};

export const mockSpendProfilesData = {
  data: {
    subscriptionUsage: buildSubscriptionUsage(
      buildBudgetCaps({ spendProfiles: [mockSpendProfileDefault, mockSpendProfile] }),
    ),
  },
};

export const mockSpendProfilesEmpty = {
  data: {
    subscriptionUsage: buildSubscriptionUsage(buildBudgetCaps({ spendProfiles: [] })),
  },
};

export const mockSpendProfilesNull = {
  data: {
    subscriptionUsage: buildSubscriptionUsage(buildBudgetCaps({ spendProfiles: null })),
  },
};

export const mockCreateSpendProfileSuccess = {
  data: {
    spendProfileCreate: {
      __typename: 'SpendProfileCreatePayload',
      spendProfile: mockSpendProfile,
      errors: [],
    },
  },
};

export const mockCreateSpendProfileErrors = {
  data: {
    spendProfileCreate: {
      __typename: 'SpendProfileCreatePayload',
      spendProfile: null,
      errors: ['Name has already been taken'],
    },
  },
};

export const mockCreateSpendProfileMultipleErrors = {
  data: {
    spendProfileCreate: {
      __typename: 'SpendProfileCreatePayload',
      spendProfile: null,
      errors: ['First error', 'Second error'],
    },
  },
};

export const mockSearchUsers = [
  {
    __typename: 'User',
    id: 'gid://gitlab/User/101',
    name: 'Diana Prince',
    username: 'diana.prince',
    avatarUrl: 'https://www.gravatar.com/avatar/aa1?s=80&d=identicon',
    webUrl: 'https://gitlab.com/diana.prince',
    webPath: '/diana.prince',
  },
  {
    __typename: 'User',
    id: 'gid://gitlab/User/102',
    name: 'Clark Kent',
    username: 'clark.kent',
    avatarUrl: 'https://www.gravatar.com/avatar/aa2?s=80&d=identicon',
    webUrl: 'https://gitlab.com/clark.kent',
    webPath: '/clark.kent',
  },
];

export const mockSearchAllUsersResult = {
  data: {
    users: {
      __typename: 'UserConnection',
      nodes: mockSearchUsers,
    },
  },
};

export const mockSearchGroupUsersResult = {
  data: {
    namespace: {
      __typename: 'Group',
      id: 'gid://gitlab/Group/1',
      users: {
        __typename: 'GroupMemberConnection',
        nodes: mockSearchUsers.map((user) => ({
          __typename: 'GroupMember',
          id: `member-${user.id}`,
          user,
        })),
        pageInfo: {
          __typename: 'PageInfo',
          hasNextPage: false,
          endCursor: null,
          startCursor: null,
        },
      },
    },
  },
};

export const mockSearchOrganizationUsersResult = {
  data: {
    organization: {
      __typename: 'Organization',
      id: 'gid://gitlab/Organizations::Organization/1',
      organizationUsers: {
        __typename: 'OrganizationUserConnection',
        nodes: mockSearchUsers.map((user) => ({
          __typename: 'OrganizationUser',
          id: `organization-user-${user.id}`,
          user,
        })),
      },
    },
  },
};
