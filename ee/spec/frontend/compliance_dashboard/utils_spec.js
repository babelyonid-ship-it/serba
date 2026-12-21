import { ApolloError } from '@apollo/client/core';
import * as utils from 'ee/compliance_dashboard/utils';
import {
  FRAMEWORKS_FILTER_TYPE_FRAMEWORK,
  FRAMEWORKS_FILTER_TYPE_PROJECT,
  FRAMEWORKS_FILTER_TYPE_GROUP,
  FRAMEWORKS_FILTER_TYPE_PROJECT_STATUS,
  DEFAULT_PROJECT_STATUS,
} from 'ee/compliance_dashboard/constants';

describe('compliance report utils', () => {
  describe('isTopLevelGroup', () => {
    const rootGroupPath = '/root';
    const childGroupPath = '/root/child';
    const otherGroupPath = '/other';

    it('returns true for root group', () => {
      expect(utils.isTopLevelGroup(rootGroupPath, rootGroupPath)).toBe(true);
    });

    it('returns false for child group', () => {
      expect(utils.isTopLevelGroup(rootGroupPath, childGroupPath)).toBe(false);
    });

    it('returns false for other group', () => {
      expect(utils.isTopLevelGroup(rootGroupPath, otherGroupPath)).toBe(false);
    });
  });

  describe('convertFrameworkIdToGraphQl', () => {
    it('should convert normal id to GraphQl compliance framework id', () => {
      const frameworkId = '123';
      expect(utils.convertFrameworkIdToGraphQl(frameworkId)).toBe(
        'gid://gitlab/ComplianceManagement::Framework/123',
      );
    });
  });

  describe('mapFiltersToUrlParams', () => {
    describe('when filters are empty', () => {
      it('marks the project status as "all"', () => {
        expect(utils.mapFiltersToUrlParams([])).toEqual({ project_status: 'all' });
      });
    });

    it('maps filters to url params', () => {
      const filters = [
        { type: FRAMEWORKS_FILTER_TYPE_PROJECT, value: { data: 'my-project' } },
        { type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK, value: { data: 'my-framework1' } },
        { type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK, value: { data: 'my-framework2' } },
        { type: FRAMEWORKS_FILTER_TYPE_GROUP, value: { data: 'my-group' } },
      ];
      expect(utils.mapFiltersToUrlParams(filters)).toEqual({
        project: 'my-project',
        group: 'my-group',
        'framework[]': ['my-framework1', 'my-framework2'],
        project_status: 'all',
      });
    });

    describe('when the framework filter operator is not equals', () => {
      let filters;

      beforeEach(() => {
        filters = [
          {
            type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK,
            value: { data: 'my-framework', operator: '!=' },
          },
        ];
      });

      it('maps frameworkExclude', () => {
        expect(utils.mapFiltersToUrlParams(filters)).toEqual({
          'not[framework][]': ['my-framework'],
          project_status: 'all',
        });
      });
    });

    describe('when a project_status filter is present', () => {
      let filters;

      beforeEach(() => {
        filters = [
          {
            type: FRAMEWORKS_FILTER_TYPE_PROJECT_STATUS,
            value: { data: 'archived', operator: '=' },
          },
        ];
      });

      it('maps project_status filter', () => {
        expect(utils.mapFiltersToUrlParams(filters)).toEqual({
          project_status: 'archived',
        });
      });
    });

    it('omits the default project_status so the default view keeps a bare URL', () => {
      const filters = [
        {
          type: FRAMEWORKS_FILTER_TYPE_PROJECT_STATUS,
          value: { data: 'non-archived', operator: '=' },
        },
        { type: FRAMEWORKS_FILTER_TYPE_PROJECT, value: { data: 'my-project' } },
      ];
      expect(utils.mapFiltersToUrlParams(filters)).toEqual({
        project: 'my-project',
      });
    });
  });

  describe('mapQueryToFilters', () => {
    describe('when query params are empty', () => {
      it('returns empty array', () => {
        expect(utils.mapQueryToFilters({})).toEqual([]);
      });
    });

    it('maps query params to filters', () => {
      const queryParams = {
        project: 'my-project',
        group: 'my-group',
        'framework[]': ['my-framework1', 'my-framework2'],
      };
      expect(utils.mapQueryToFilters(queryParams)).toEqual([
        { type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK, value: { data: 'my-framework1', operator: '=' } },
        { type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK, value: { data: 'my-framework2', operator: '=' } },
        {
          type: FRAMEWORKS_FILTER_TYPE_PROJECT,
          value: { data: 'my-project', operator: 'matches' },
        },
        { type: FRAMEWORKS_FILTER_TYPE_GROUP, value: { data: 'my-group', operator: 'matches' } },
      ]);
    });

    describe('when the not[framework][] query param is set', () => {
      let queryParams;

      beforeEach(() => {
        queryParams = { 'not[framework][]': ['my-framework1', 'my-framework2'] };
      });

      it('maps frameworkExclude', () => {
        expect(utils.mapQueryToFilters(queryParams)).toEqual([
          {
            type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK,
            value: { data: 'my-framework1', operator: '!=' },
          },
          {
            type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK,
            value: { data: 'my-framework2', operator: '!=' },
          },
        ]);
      });
    });

    describe('when the query has not[framework][] and project params', () => {
      let queryParams;

      beforeEach(() => {
        queryParams = {
          project: 'my-project',
          'not[framework][]': ['my-framework1', 'my-framework2'],
        };
      });

      it('maps the query back to frameworkExclude filters', () => {
        expect(utils.mapQueryToFilters(queryParams)).toEqual([
          {
            type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK,
            value: { data: 'my-framework1', operator: '!=' },
          },
          {
            type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK,
            value: { data: 'my-framework2', operator: '!=' },
          },
          {
            type: FRAMEWORKS_FILTER_TYPE_PROJECT,
            value: { data: 'my-project', operator: 'matches' },
          },
        ]);
      });
    });

    describe('when the project_status query param is set', () => {
      let queryParams;

      beforeEach(() => {
        queryParams = { project_status: 'archived' };
      });

      it('maps project_status filter', () => {
        expect(utils.mapQueryToFilters(queryParams)).toEqual([
          {
            type: FRAMEWORKS_FILTER_TYPE_PROJECT_STATUS,
            value: { data: 'archived', operator: '=' },
          },
        ]);
      });
    });

    it('maps project_status "all" to no token because it is the cleared state', () => {
      expect(utils.mapQueryToFilters({ project_status: 'all' })).toEqual([]);
    });
  });

  describe('withDefaultProjectStatus', () => {
    const projectFilter = {
      type: FRAMEWORKS_FILTER_TYPE_PROJECT,
      value: { data: 'my-project', operator: 'matches' },
    };

    describe('when no project status token is present', () => {
      it('appends the non-archived token', () => {
        expect(utils.withDefaultProjectStatus([projectFilter])).toEqual([
          projectFilter,
          {
            type: FRAMEWORKS_FILTER_TYPE_PROJECT_STATUS,
            value: { data: DEFAULT_PROJECT_STATUS, operator: '=' },
          },
        ]);
      });
    });

    describe('when a project status token is present', () => {
      let filters;

      beforeEach(() => {
        filters = [
          projectFilter,
          {
            type: FRAMEWORKS_FILTER_TYPE_PROJECT_STATUS,
            value: { data: 'archived', operator: '=' },
          },
        ];
      });

      it('returns the filters untouched', () => {
        expect(utils.withDefaultProjectStatus(filters)).toBe(filters);
      });
    });
  });

  describe('checkFilterForChange', () => {
    let currentFilters;
    let newFilters;

    describe('when both filters are empty', () => {
      beforeEach(() => {
        currentFilters = [];
        newFilters = [];
      });

      it('returns false', () => {
        expect(utils.checkFilterForChange({ currentFilters, newFilters })).toBe(false);
      });
    });

    describe('when project filter has changed', () => {
      beforeEach(() => {
        currentFilters = {
          project: 'framework 1',
          framework: '',
          project_status: 'non-archived',
        };
        newFilters = {
          project: 'framework 2',
          framework: '',
          project_status: 'non-archived',
        };
      });

      it('returns true', () => {
        expect(utils.checkFilterForChange({ currentFilters, newFilters })).toBe(true);
      });
    });

    describe('when framework filter has changed', () => {
      beforeEach(() => {
        currentFilters = { project: '', 'framework[]': ['old-framework'] };
        newFilters = {
          project: '',
          framework: ['old-framework', 'new-framework'],
          project_status: 'non-archived',
        };
      });

      it('returns true', () => {
        expect(utils.checkFilterForChange({ currentFilters, newFilters })).toBe(true);
      });
    });

    describe('when group filter has changed', () => {
      beforeEach(() => {
        currentFilters = {
          project: '',
          'framework[]': ['old-framework'],
          group: 'old-group',
        };
        newFilters = {
          ...currentFilters,
          group: 'new-group',
        };
      });

      it('returns true', () => {
        expect(utils.checkFilterForChange({ currentFilters, newFilters })).toBe(true);
      });
    });

    describe('when frameworkExclude filter has changed', () => {
      beforeEach(() => {
        currentFilters = {
          project: '',
          'framework[]': ['current-framework'],
        };
        newFilters = { project: '', 'not[framework][]': ['current-framework'] };
      });

      it('returns true', () => {
        expect(utils.checkFilterForChange({ currentFilters, newFilters })).toBe(true);
      });
    });

    describe('when project_status filter has changed', () => {
      beforeEach(() => {
        currentFilters = {
          project: '',
          project_status: undefined,
        };
        newFilters = { project: '', project_status: 'archived' };
      });

      it('returns true', () => {
        expect(utils.checkFilterForChange({ currentFilters, newFilters })).toBe(true);
      });
    });

    describe('when filters have not changed', () => {
      beforeEach(() => {
        currentFilters = {
          project: '',
          framework: 'current-framework',
          project_status: 'non-archived',
        };
        newFilters = {
          project: '',
          framework: 'current-framework',
          project_status: 'non-archived',
        };
      });

      it('returns false', () => {
        expect(utils.checkFilterForChange({ currentFilters, newFilters })).toBe(false);
      });
    });
  });

  describe('checkGraphQLFilterForChange', () => {
    let currentFilters;
    let newFilters;

    describe('when both filters are empty', () => {
      beforeEach(() => {
        currentFilters = {};
        newFilters = {};
      });

      it('returns false', () => {
        expect(utils.checkGraphQLFilterForChange({ currentFilters, newFilters })).toBe(false);
      });
    });

    describe('when current filters are empty', () => {
      beforeEach(() => {
        currentFilters = {};
        newFilters = { project: 'new-project' };
      });

      it('returns true', () => {
        expect(utils.checkGraphQLFilterForChange({ currentFilters, newFilters })).toBe(true);
      });
    });

    describe('when new filters are empty', () => {
      beforeEach(() => {
        currentFilters = { project: 'old-project' };
        newFilters = {};
      });

      it('returns true', () => {
        expect(utils.checkGraphQLFilterForChange({ currentFilters, newFilters })).toBe(true);
      });
    });

    describe('when project filter has changed', () => {
      beforeEach(() => {
        currentFilters = { project: 'old-project' };
        newFilters = { project: 'new-project' };
      });

      it('returns true', () => {
        expect(utils.checkGraphQLFilterForChange({ currentFilters, newFilters })).toBe(true);
      });
    });

    describe('when frameworks filter has changed', () => {
      beforeEach(() => {
        currentFilters = { frameworks: ['old-framework'] };
        newFilters = { frameworks: ['new-framework'] };
      });

      it('returns true', () => {
        expect(utils.checkGraphQLFilterForChange({ currentFilters, newFilters })).toBe(true);
      });
    });

    describe('when frameworksNot filter has changed', () => {
      beforeEach(() => {
        currentFilters = { frameworksNot: ['old-framework'] };
        newFilters = { frameworksNot: ['new-framework'] };
      });

      it('returns true', () => {
        expect(utils.checkGraphQLFilterForChange({ currentFilters, newFilters })).toBe(true);
      });
    });

    describe('when group filter has changed', () => {
      beforeEach(() => {
        currentFilters = { groupPath: 'old-group' };
        newFilters = { groupPath: 'new-group' };
      });

      it('returns true', () => {
        expect(utils.checkGraphQLFilterForChange({ currentFilters, newFilters })).toBe(true);
      });
    });

    describe('when filters have not changed', () => {
      beforeEach(() => {
        currentFilters = {
          project: 'same-project',
          frameworks: ['same-framework'],
          frameworksNot: ['same-framework-not'],
          group: 'same-group',
        };
        newFilters = { ...currentFilters };
      });

      it('returns false', () => {
        expect(utils.checkGraphQLFilterForChange({ currentFilters, newFilters })).toBe(false);
      });
    });

    describe('when non-relevant filters have changed', () => {
      beforeEach(() => {
        currentFilters = {
          project: 'same-project',
          frameworks: ['same-framework'],
          otherFilter: 'old-value',
        };
        newFilters = {
          project: 'same-project',
          frameworks: ['same-framework'],
          otherFilter: 'new-value',
        };
      });

      it('returns false', () => {
        expect(utils.checkGraphQLFilterForChange({ currentFilters, newFilters })).toBe(false);
      });
    });
  });

  describe('isGraphqlFieldMissingError', () => {
    const graphqlError = new ApolloError({
      graphQLErrors: [
        {
          message: "Field 'foo' doesn't exist on type 'Project'",
        },
      ],
    });

    describe('when error looks like graphql one and references correct field', () => {
      it('returns true', () => {
        expect(utils.isGraphqlFieldMissingError(graphqlError, 'foo')).toBe(true);
      });
    });

    describe('when error looks like graphql one but references other field', () => {
      it('returns false', () => {
        expect(utils.isGraphqlFieldMissingError(graphqlError, 'bar')).toBe(false);
      });
    });

    it('returns false for other errors', () => {
      expect(utils.isGraphqlFieldMissingError(new Error('test'), 'foo')).toBe(false);
    });
  });

  describe('getControls', () => {
    describe.each([[], null, undefined])('when requirementControlNodes is %p', (nodes) => {
      let requirementControlNodes;

      beforeEach(() => {
        requirementControlNodes = nodes;
      });

      it('returns empty array', () => {
        expect(utils.getControls(requirementControlNodes, [])).toEqual([]);
      });
    });

    it('filters out controls with unsupported control types', () => {
      const requirementControlNodes = [
        { name: 'control1', controlType: 'internal' },
        { name: 'control2', controlType: 'unsupported' },
        { name: 'control3', controlType: 'external', externalUrl: 'https://example.com' },
      ];
      const complianceRequirementControls = [];

      const result = utils.getControls(requirementControlNodes, complianceRequirementControls);

      expect(result).toHaveLength(2);
      expect(result[0].name).toBe('control1');
      expect(result[1].name).toBe('control3');
    });

    it('sets displayValue to external control URL label for external controls', () => {
      const externalUrl = 'https://example.com';
      const externalControlName = 'External control';
      const requirementControlNodes = [
        { name: 'control1', controlType: 'external', externalUrl, externalControlName },
      ];
      const complianceRequirementControls = [];

      const result = utils.getControls(requirementControlNodes, complianceRequirementControls);

      expect(result[0].displayValue).toBe(externalControlName);
    });

    it('sets displayValue to matching GitLab control name for internal controls', () => {
      const controlName = 'control-id';
      const gitLabControlName = 'GitLab Control Name';
      const requirementControlNodes = [{ name: controlName, controlType: 'internal' }];
      const complianceRequirementControls = [{ id: controlName, name: gitLabControlName }];

      const result = utils.getControls(requirementControlNodes, complianceRequirementControls);

      expect(result[0].displayValue).toBe(gitLabControlName);
    });

    describe('when no matching GitLab control found', () => {
      let requirementControlNodes;
      let complianceRequirementControls;

      beforeEach(() => {
        requirementControlNodes = [{ name: 'nonexistent-control', controlType: 'internal' }];
        complianceRequirementControls = [{ id: 'different-control', name: 'Different Control' }];
      });

      it('sets displayValue to unknown label', () => {
        const result = utils.getControls(requirementControlNodes, complianceRequirementControls);

        expect(result[0].displayValue).toBe('Unknown');
      });
    });

    describe('when requirementControlNodes is not an array', () => {
      let requirementControlNodes;

      beforeEach(() => {
        requirementControlNodes = 'not-an-array';
      });

      it('returns empty array', () => {
        expect(utils.getControls(requirementControlNodes, [])).toEqual([]);
      });
    });

    it('handles mixed internal and external controls correctly', () => {
      const internalControlId = 'internal-control';
      const internalControlName = 'Internal Control';
      const externalUrl = 'https://example.com';
      const externalControlName = 'External control';

      const requirementControlNodes = [
        { name: internalControlId, controlType: 'internal' },
        { name: 'external-control', controlType: 'external', externalUrl, externalControlName },
        { name: 'unknown-internal', controlType: 'internal' },
      ];

      const complianceRequirementControls = [{ id: internalControlId, name: internalControlName }];

      const result = utils.getControls(requirementControlNodes, complianceRequirementControls);

      expect(result).toHaveLength(3);
      expect(result[0].displayValue).toBe(internalControlName);
      expect(result[1].displayValue).toBe(externalControlName);
      expect(result[2].displayValue).toBe('Unknown');
    });
  });

  describe('mapFiltersToGraphQLVariables', () => {
    describe('when no filters are provided', () => {
      it('returns an empty object', () => {
        expect(utils.mapFiltersToGraphQLVariables([])).toStrictEqual({});
      });
    });

    it('correctly processes project filter', () => {
      const filters = [
        {
          type: FRAMEWORKS_FILTER_TYPE_PROJECT,
          value: { data: 'project-1' },
        },
      ];

      expect(utils.mapFiltersToGraphQLVariables(filters)).toStrictEqual({
        project: 'project-1',
      });
    });

    it('correctly processes group filter', () => {
      const filters = [
        {
          type: FRAMEWORKS_FILTER_TYPE_GROUP,
          value: { data: 'group-1' },
        },
      ];

      expect(utils.mapFiltersToGraphQLVariables(filters)).toStrictEqual({
        groupPath: 'group-1',
      });
    });

    it('correctly processes framework include filters', () => {
      const filters = [
        {
          type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK,
          value: { data: 'framework-1', operator: '=' },
        },
        {
          type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK,
          value: { data: 'framework-2', operator: '=' },
        },
      ];

      expect(utils.mapFiltersToGraphQLVariables(filters)).toStrictEqual({
        frameworks: ['framework-1', 'framework-2'],
      });
    });

    it('correctly processes framework exclude filters', () => {
      const filters = [
        {
          type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK,
          value: { data: 'framework-1', operator: '!=' },
        },
        {
          type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK,
          value: { data: 'framework-2', operator: '!=' },
        },
      ];

      expect(utils.mapFiltersToGraphQLVariables(filters)).toStrictEqual({
        frameworksNot: ['framework-1', 'framework-2'],
      });
    });

    it('correctly processes mixed framework filters', () => {
      const filters = [
        {
          type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK,
          value: { data: 'framework-1', operator: '=' },
        },
        {
          type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK,
          value: { data: 'framework-2', operator: '!=' },
        },
      ];

      expect(utils.mapFiltersToGraphQLVariables(filters)).toStrictEqual({
        frameworks: ['framework-1'],
        frameworksNot: ['framework-2'],
      });
    });

    it('correctly processes all filter types together', () => {
      const filters = [
        {
          type: FRAMEWORKS_FILTER_TYPE_PROJECT,
          value: { data: 'project-1' },
        },
        {
          type: FRAMEWORKS_FILTER_TYPE_GROUP,
          value: { data: 'group-1' },
        },
        {
          type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK,
          value: { data: 'framework-1', operator: '=' },
        },
        {
          type: FRAMEWORKS_FILTER_TYPE_FRAMEWORK,
          value: { data: 'framework-2', operator: '!=' },
        },
      ];

      expect(utils.mapFiltersToGraphQLVariables(filters)).toStrictEqual({
        project: 'project-1',
        groupPath: 'group-1',
        frameworks: ['framework-1'],
        frameworksNot: ['framework-2'],
      });
    });
  });

  describe('mergeAdditionalPolicies', () => {
    const baseFramework = {
      id: '1',
      name: 'Framework A',
      securityPolicies: {
        nodes: [{ type: 'approval_policy', name: 'Policy 1' }],
        pageInfo: { hasNextPage: true, endCursor: 'cursor1' },
      },
    };

    describe.each([null, undefined])('when additional policies are %p', (additional) => {
      it('returns the framework unchanged', () => {
        expect(utils.mergeAdditionalPolicies(baseFramework, additional)).toBe(baseFramework);
      });
    });

    it('merges additional nodes into securityPolicies', () => {
      const additional = {
        nodes: [{ type: 'scan_execution_policy', name: 'Policy 2' }],
        pageInfo: { hasNextPage: false, endCursor: 'cursor2' },
      };

      expect(utils.mergeAdditionalPolicies(baseFramework, additional)).toStrictEqual({
        ...baseFramework,
        securityPolicies: {
          nodes: [...baseFramework.securityPolicies.nodes, ...additional.nodes],
          pageInfo: additional.pageInfo,
        },
      });
    });

    it('uses pageInfo from additional, not from the base framework', () => {
      const additional = {
        nodes: [],
        pageInfo: { hasNextPage: false, endCursor: null },
      };

      const result = utils.mergeAdditionalPolicies(baseFramework, additional);

      expect(result.securityPolicies.pageInfo).toStrictEqual(additional.pageInfo);
    });

    it('does not mutate the original framework', () => {
      const additional = {
        nodes: [{ type: 'scan_execution_policy', name: 'Policy 2' }],
        pageInfo: { hasNextPage: false, endCursor: 'cursor2' },
      };
      const originalNodes = [...baseFramework.securityPolicies.nodes];

      utils.mergeAdditionalPolicies(baseFramework, additional);

      expect(baseFramework.securityPolicies.nodes).toStrictEqual(originalNodes);
    });
  });

  describe('getPolicyUrl', () => {
    const GROUP_PATH = 'my-org';
    const GROUP_POLICIES_PATH = `/groups/${GROUP_PATH}/-/security/policies`;
    const PARENT_GROUP_PATH = 'parent-org';

    const makePolicy = ({ fullPath, name = 'my-policy', type = 'scan_execution_policy' }) => ({
      name,
      type,
      source: fullPath ? { namespace: { fullPath } } : {},
    });

    describe('when the policy source namespace is missing', () => {
      let policy;

      beforeEach(() => {
        policy = makePolicy({ fullPath: null });
      });

      it('returns the group security policies path', () => {
        expect(utils.getPolicyUrl(policy, GROUP_PATH, GROUP_POLICIES_PATH)).toBe(
          GROUP_POLICIES_PATH,
        );
      });
    });

    describe('when the policy source namespace fullPath is undefined', () => {
      let policy;

      beforeEach(() => {
        policy = { name: 'my-policy', type: 'scan_execution_policy', source: { namespace: {} } };
      });

      it('returns the group security policies path', () => {
        expect(utils.getPolicyUrl(policy, GROUP_PATH, GROUP_POLICIES_PATH)).toBe(
          GROUP_POLICIES_PATH,
        );
      });
    });

    describe('when the policy belongs to a different group', () => {
      let policy;

      beforeEach(() => {
        policy = makePolicy({ fullPath: PARENT_GROUP_PATH });
      });

      it('returns the source group policies index', () => {
        expect(utils.getPolicyUrl(policy, GROUP_PATH, GROUP_POLICIES_PATH)).toBe(
          `/groups/${PARENT_GROUP_PATH}/-/security/policies`,
        );
      });
    });

    describe('when groupSecurityPoliciesPath is not provided', () => {
      let policy;

      beforeEach(() => {
        policy = makePolicy({ fullPath: GROUP_PATH });
      });

      it('returns the source group policies index', () => {
        expect(utils.getPolicyUrl(policy, GROUP_PATH, undefined)).toBe(
          `/groups/${GROUP_PATH}/-/security/policies`,
        );
      });
    });

    describe('when the policy belongs to the current group', () => {
      let policy;

      beforeEach(() => {
        policy = makePolicy({ fullPath: GROUP_PATH });
      });

      it('returns the policy edit URL', () => {
        expect(utils.getPolicyUrl(policy, GROUP_PATH, GROUP_POLICIES_PATH)).toBe(
          `${GROUP_POLICIES_PATH}/my-policy/edit?type=scan_execution_policy`,
        );
      });
    });
  });

  describe('isInheritedFramework', () => {
    const currentNamespaceId = 'gid://gitlab/Group/123';

    describe.each`
      description                                                | framework                                                     | namespaceId           | expected
      ${'framework is null'}                                     | ${null}                                                       | ${currentNamespaceId} | ${false}
      ${'currentNamespaceId is missing'}                         | ${{ namespace: { id: 'gid://gitlab/Group/456' } }}            | ${null}               | ${false}
      ${'framework namespace is same as current namespace'}      | ${{ namespace: { id: 'gid://gitlab/Group/123' } }}            | ${currentNamespaceId} | ${false}
      ${'framework namespace matches by numeric ID'}             | ${{ namespace: { id: 'gid://gitlab/Namespace/123' } }}        | ${currentNamespaceId} | ${false}
      ${'framework namespace is different'}                      | ${{ namespace: { id: 'gid://gitlab/Group/456' } }}            | ${currentNamespaceId} | ${true}
      ${'framework namespace is null without namespaceId'}       | ${{ namespace: null }}                                        | ${currentNamespaceId} | ${true}
      ${'rolling upgrade: namespace is null, local namespaceId'} | ${{ namespace: null, namespaceId: currentNamespaceId }}       | ${currentNamespaceId} | ${false}
      ${'unreadable CSP: namespace is null, other namespaceId'}  | ${{ namespace: null, namespaceId: 'gid://gitlab/Group/456' }} | ${currentNamespaceId} | ${true}
      ${'framework namespace is undefined'}                      | ${{}}                                                         | ${currentNamespaceId} | ${false}
      ${'framework namespace has no id'}                         | ${{ namespace: {} }}                                          | ${currentNamespaceId} | ${false}
    `('when $description', ({ framework, namespaceId, expected }) => {
      it(`returns ${expected}`, () => {
        expect(utils.isInheritedFramework(framework, namespaceId)).toBe(expected);
      });
    });
  });
});
