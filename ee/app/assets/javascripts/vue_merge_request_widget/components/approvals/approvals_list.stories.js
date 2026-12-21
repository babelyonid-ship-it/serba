import createMockApollo from 'helpers/mock_apollo_helper';
import approvalRulesQuery from './queries/approval_rules.query.graphql';
import ApprovalsList from './approvals_list.vue';

// Fields must match the `User` fragment in app/assets/javascripts/graphql_shared/fragments/user.fragment.graphql.
// A mock that drifts from the fragment hides schema changes from the story.
const makeUsers = (count, offset = 0) =>
  Array.from({ length: count }, (_, i) => ({
    __typename: 'UserCore',
    id: `gid://gitlab/User/${offset + i + 1}`,
    avatarUrl: '',
    name: `User ${offset + i + 1}`,
    username: `user${offset + i + 1}`,
    webUrl: `/user${offset + i + 1}`,
    webPath: `/user${offset + i + 1}`,
  }));

// Fields must match the `MergeRequestApprovalRule` fragment in
// ee/app/assets/javascripts/graphql_shared/fragments/merge_request.approval_rule.fragment.graphql.
const makeRule = ({ id, name, patterns, approvers, approved = false, approvedBy = 0 }) => ({
  __typename: 'ApprovalRule',
  id: `gid://gitlab/ApprovalRule/${id}`,
  type: 'CODE_OWNER',
  approved,
  approvalsRequired: 1,
  invalid: false,
  allowMergeWhenInvalid: false,
  name,
  patterns,
  section: name,
  approvedBy: { __typename: 'UserCoreConnection', nodes: makeUsers(approvedBy, 500) },
  commentedBy: { __typename: 'UserCoreConnection', nodes: makeUsers(approvedBy ? 0 : 1, 600) },
  eligibleApprovers: makeUsers(approvers),
  scanResultPolicies: [],
});

const rules = [
  {
    ...makeRule({ id: 1, name: 'Any eligible user', patterns: [], approvers: 0, approved: true }),
    type: 'ANY_APPROVER',
    approvalsRequired: 0,
  },
  makeRule({
    id: 2,
    name: 'Usage Quotas',
    patterns: ['/**/javascripts/usage_quotas/'],
    approvers: 3,
    approved: true,
    approvedBy: 1,
  }),
  makeRule({
    id: 3,
    name: 'Maintainers',
    patterns: ['/config/vue_shared_allowlist.txt'],
    approvers: 5,
  }),
  makeRule({
    id: 4,
    name: 'Maintainers',
    patterns: ['/ee/spec/features/'],
    approvers: 250,
    approvedBy: 1,
  }),
  makeRule({
    id: 5,
    name: 'Maintainers',
    patterns: [
      '/app/assets/',
      '/ee/app/assets/',
      '/ee/spec/frontend/',
      '/spec/frontend/',
      '/ee/app/assets/javascripts/vue_merge_request_widget/components/approvals/approvals_list.vue',
    ],
    approvers: 80,
  }),
];

// The response shape must match ./queries/approval_rules.query.graphql.
const createApolloProvider = () =>
  createMockApollo([
    [
      approvalRulesQuery,
      () => ({
        data: {
          project: {
            __typename: 'Project',
            id: 'gid://gitlab/Project/1',
            mergeRequest: {
              __typename: 'MergeRequest',
              id: null,
              approvalState: {
                __typename: 'MergeRequestApprovalState',
                invalidApproversRules: [],
                rules,
              },
            },
          },
        },
      }),
    ],
  ]);

export default {
  component: ApprovalsList,
  title: 'ee/vue_merge_request_widget/components/approvals/approvals_list',
  parameters: {
    a11y: {
      config: {
        rules: [
          // Disables 'empty-table-header' because the status icon and avatar columns have no header text.
          { id: 'empty-table-header', enabled: false },
        ],
      },
    },
  },
};

const Template = (_, { argTypes }) => ({
  components: { ApprovalsList },
  apolloProvider: createApolloProvider(),
  props: Object.keys(argTypes),
  template: `
    <div class="gl-@container/panel gl-overflow-auto gl-border gl-rounded-lg" style="resize: horizontal; width: 100%; max-width: 100%; min-width: 320px">
      <approvals-list v-bind="$props" />
    </div>
  `,
});

export const Default = Template.bind({});
Default.args = {
  projectPath: 'gitlab-org/gitlab',
  iid: '1',
};
