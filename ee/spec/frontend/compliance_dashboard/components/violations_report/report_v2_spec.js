import { GlAlert, GlLoadingIcon, GlTable, GlKeysetPagination } from '@gitlab/ui';
import { mount, shallowMount } from '@vue/test-utils';
import VueApollo from 'vue-apollo';
import Vue, { nextTick } from 'vue';
import { statusesInfo } from 'ee/compliance_dashboard/components/standards_adherence_report/components/details_drawer/statuses_info';
import { extendedWrapper } from 'helpers/vue_test_utils_helper';
import ComplianceViolationsReportV2, {
  VIOLATION_PAGE_SIZE,
} from 'ee/compliance_dashboard/components/violations_report/report_v2.vue';
import { ComplianceViolationStatusDropdown } from 'ee/vue_shared/compliance';
import ComplianceFrameworkBadge from 'ee/compliance_dashboard/components/shared/framework_badge.vue';
import groupComplianceViolationsQuery from 'ee/compliance_violations/graphql/compliance_violations.query.graphql';
import updateProjectComplianceViolation from 'ee/compliance_violations/graphql/mutations/update_project_compliance_violation.mutation.graphql';
import complianceRequirementControlsQuery from 'ee/compliance_dashboard/graphql/compliance_requirement_controls.query.graphql';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { localeDateFormat } from '~/lib/utils/datetime/locale_dateformat';

Vue.use(VueApollo);

jest.mock('~/graphql_shared/utils', () => ({
  getIdFromGraphQLId: jest.fn(),
}));

describe('ComplianceViolationsReportV2 component', () => {
  let wrapper;

  const groupPath = 'group-path';

  const mockViolationsResponse = {
    data: {
      group: {
        id: 'gid://gitlab/Group/1',
        name: 'Test Group',
        projectComplianceViolations: {
          nodes: [
            {
              id: 'gid://gitlab/ComplianceViolation/1',
              createdAt: '2025-06-08T10:00:00Z',
              status: 'detected',
              project: {
                id: 'gid://gitlab/Project/1',
                name: 'Frontend Project',
                fullPath: 'foo/bar',
              },
              complianceControl: {
                id: 'gid://gitlab/ComplianceControl/1',
                name: 'scanner_sast_running',
                complianceRequirement: {
                  id: 'gid://gitlab/ComplianceRequirement/1',
                  name: 'Code Review Requirement',
                  framework: {
                    id: 'gid://gitlab/ComplianceFramework/1',
                    name: 'SOX Framework',
                    color: '#1f75cb',
                    default: false,
                    description: 'Sarbanes-Oxley compliance framework',
                  },
                },
              },
              aiAuditEventId: null,
              auditEvent: {
                id: 'gid://gitlab/AuditEvent/1',
                createdAt: '2025-06-08T09:30:00Z',
                details: JSON.stringify({
                  event_name: 'request_to_compliance_external_control_failed',
                  author_name: 'Administrator',
                  author_class: 'Gitlab::Audit::UnauthenticatedAuthor',
                  target_id: 30,
                  target_type:
                    'ComplianceManagement::ComplianceFramework::ComplianceRequirementsControl',
                  target_details: 'External control',
                  custom_message: 'Request to compliance requirement external failed.',
                  ip_address: null,
                  entity_path: 'p-compliance-group-1748445340/subgroup_1748445340/project-83',
                }),
                eventName: 'merge_request_approval_operation',
                entityPath: 'foo/bar',
                entityType: 'Project',
                targetId: '1',
                targetDetails: 'Merge request #123',
                targetType: 'MergeRequest',
                author: {
                  id: 'gid://gitlab/User/1',
                  name: 'John Doe',
                  username: 'johndoe',
                },
              },
            },
          ],
          pageInfo: {
            hasNextPage: false,
            hasPreviousPage: false,
            startCursor: 'cursor1',
            endCursor: 'cursor1',
          },
        },
      },
    },
  };

  const mockViolationsResponseWithPagination = {
    data: {
      group: {
        id: 'gid://gitlab/Group/1',
        name: 'Test Group',
        projectComplianceViolations: {
          nodes: [
            {
              id: 'gid://gitlab/ComplianceViolation/1',
              createdAt: '2025-06-08T10:00:00Z',
              status: 'detected',
              linkedAuditEventId: 'audit_event_1',
              project: {
                id: 'gid://gitlab/Project/1',
                name: 'Frontend Project',
                fullPath: 'foo/bar',
              },
              complianceControl: {
                id: 'gid://gitlab/ComplianceControl/1',
                name: 'minimum_approvals_required_1',
                complianceRequirement: {
                  id: 'gid://gitlab/ComplianceRequirement/1',
                  name: 'Code Review Requirement',
                  framework: {
                    id: 'gid://gitlab/ComplianceFramework/1',
                    name: 'SOX Framework',
                    color: '#1f75cb',
                    default: false,
                    description: 'Sarbanes-Oxley compliance framework',
                  },
                },
              },
              aiAuditEventId: null,
              auditEvent: null,
            },
            {
              id: 'gid://gitlab/ComplianceViolation/2',
              createdAt: '2025-06-09T10:00:00Z',
              status: 'resolved',
              linkedAuditEventId: 'audit_event_2',
              project: {
                id: 'gid://gitlab/Project/2',
                name: 'Backend Project',
                fullPath: 'foo/baz',
              },
              complianceControl: {
                id: 'gid://gitlab/ComplianceControl/2',
                name: 'scanner_sast_running',
                complianceRequirement: {
                  id: 'gid://gitlab/ComplianceRequirement/2',
                  name: 'Approval Requirement',
                  framework: {
                    id: 'gid://gitlab/ComplianceFramework/2',
                    name: 'GDPR Framework',
                    color: '#d73a49',
                    default: true,
                    description: 'General Data Protection Regulation framework',
                  },
                },
              },
              aiAuditEventId: null,
              auditEvent: null,
            },
          ],
          pageInfo: {
            hasNextPage: true,
            hasPreviousPage: false,
            startCursor: 'cursor1',
            endCursor: 'cursor2',
          },
        },
      },
    },
  };

  const mockGraphQlSuccess = jest.fn().mockResolvedValue(mockViolationsResponse);
  const mockGraphQlLoading = jest.fn().mockResolvedValue(new Promise(() => {}));
  const mockGraphQlError = jest.fn().mockRejectedValue(new Error('GraphQL error'));

  const mockUpdateMutationSuccess = jest.fn().mockResolvedValue({
    data: {
      updateProjectComplianceViolation: {
        clientMutationId: 'test-id',
        errors: [],
        complianceViolation: {
          id: 'gid://gitlab/ComplianceViolation/1',
          status: 'RESOLVED',
          createdAt: '2025-06-08T10:00:00Z',
          complianceControl: {
            name: 'SOX - Code Review Required',
            complianceRequirement: {
              name: 'basic code regulation',
              framework: {
                id: 'gid://gitlab/ComplianceManagement::Framework/3',
                color: '#cd5b45',
                default: false,
                name: 'SOC 2',
                description: 'SOC 2 description',
              },
            },
          },
          project: {
            id: 'gid://gitlab/Project/1',
            nameWithNamespace: 'GitLab.org / GitLab Test',
            fullPath: 'gitlab-org/gitlab-test',
            webUrl: 'https://localhost:3000/gitlab/org/gitlab-test',
          },
        },
      },
    },
  });

  const mockUpdateMutationError = jest.fn().mockRejectedValue(new Error('Mutation error'));

  const findErrorMessage = () => wrapper.findComponent(GlAlert);
  const findViolationsTable = () => wrapper.findComponent(GlTable);
  const findTableLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findStatusDropdown = () => wrapper.findComponent(ComplianceViolationStatusDropdown);
  const findPagination = () => wrapper.findComponent(GlKeysetPagination);
  const findFrameworkBadge = () => wrapper.findComponent(ComplianceFrameworkBadge);

  const tableRows = () => wrapper.findAll('tbody tr');

  const mockControlDefinitionsResponse = {
    data: {
      complianceRequirementControls: {
        controlExpressions: [],
      },
    },
  };

  const createMockApolloProvider = (
    resolverMock = mockGraphQlLoading,
    mutationMock = mockUpdateMutationSuccess,
  ) => {
    return createMockApollo([
      [groupComplianceViolationsQuery, resolverMock],
      [updateProjectComplianceViolation, mutationMock],
      [
        complianceRequirementControlsQuery,
        jest.fn().mockResolvedValue(mockControlDefinitionsResponse),
      ],
    ]);
  };

  const createComponent = ({
    mountFn = shallowMount,
    resolverMock = mockGraphQlLoading,
    mutationMock = mockUpdateMutationSuccess,
  } = {}) => {
    return extendedWrapper(
      mountFn(ComplianceViolationsReportV2, {
        apolloProvider: createMockApolloProvider(resolverMock, mutationMock),
        propsData: {
          groupPath,
        },
        stubs: {
          GlTable: false,
          ComplianceFrameworkBadge: false,
        },
      }),
    );
  };

  describe('default behavior', () => {
    beforeEach(() => {
      wrapper = createComponent();
    });

    it('does not render an error message', () => {
      expect(findErrorMessage().exists()).toBe(false);
    });

    it('renders the violations table', () => {
      expect(findViolationsTable().exists()).toBe(true);
    });
  });

  describe('when initializing', () => {
    beforeEach(() => {
      wrapper = createComponent({ mountFn: mount, resolverMock: mockGraphQlLoading });
    });

    it('renders the table loading icon', () => {
      expect(findViolationsTable().exists()).toBe(true);
      expect(findTableLoadingIcon().exists()).toBe(true);
    });

    it('fetches the list of compliance violations', () => {
      expect(mockGraphQlLoading).toHaveBeenCalledTimes(1);
      expect(mockGraphQlLoading).toHaveBeenCalledWith({
        fullPath: groupPath,
        first: VIOLATION_PAGE_SIZE,
        after: null,
        before: null,
        filters: undefined,
      });
    });
  });

  describe('when the query fails', () => {
    beforeEach(async () => {
      wrapper = createComponent({ resolverMock: mockGraphQlError });
      await waitForPromises();
    });

    it('renders the error message', () => {
      expect(findErrorMessage().exists()).toBe(true);
      expect(findErrorMessage().text()).toBe(
        'Unable to load the compliance violations report. Refresh the page and try again.',
      );
    });
  });

  describe('when there are violations', () => {
    beforeEach(async () => {
      wrapper = createComponent({ mountFn: mount, resolverMock: mockGraphQlSuccess });
      await waitForPromises();
    });

    it('does not render the table loading icon', () => {
      expect(findTableLoadingIcon().exists()).toBe(false);
    });

    it('renders violation data correctly', () => {
      const firstRow = tableRows().at(0);

      expect(tableRows()).toHaveLength(1);
      expect(firstRow.text()).toContain('Frontend Project');
      expect(firstRow.text()).toContain('SAST running');
      expect(firstRow.text()).toContain('Request to compliance requirement external failed.');
      expect(firstRow.text()).toContain('By John Doe');
    });

    it('renders status dropdown', () => {
      const statusDropdown = findStatusDropdown();

      expect(statusDropdown.exists()).toBe(true);
      expect(statusDropdown.props('disabled')).toBe(false);
      expect(statusDropdown.props('value')).toBe('detected');
      expect(statusDropdown.vm.selectedOption.text).toBe('Detected');
    });

    it('displays framework badge text in the compliance control column', () => {
      const frameworkBadge = findFrameworkBadge();
      const firstRow = tableRows().at(0);

      expect(frameworkBadge.exists()).toBe(true);
      expect(firstRow.text()).toContain('SOX Framework');
    });

    it('renders the date detected in the locale-aware format', () => {
      const dateCell = tableRows().at(0).findAll('td').at(4).text();

      expect(dateCell).toBe(
        localeDateFormat.asDateTimeWithTimezone.format(new Date('2025-06-08T10:00:00Z')),
      );
      expect(dateCell).not.toMatch(/\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}/);
    });
  });

  describe('when there are no violations', () => {
    beforeEach(async () => {
      const emptyResponse = {
        data: {
          group: {
            id: 'gid://gitlab/Group/1',
            name: 'Test Group',
            projectComplianceViolations: {
              nodes: [],
              pageInfo: {
                hasNextPage: false,
                hasPreviousPage: false,
                startCursor: null,
                endCursor: null,
              },
            },
          },
        },
      };
      const mockResolver = jest.fn().mockResolvedValue(emptyResponse);
      wrapper = createComponent({ mountFn: mount, resolverMock: mockResolver });
      await waitForPromises();
    });

    it('renders the empty table message', () => {
      expect(findViolationsTable().text()).toContain('No violations found');
    });
  });

  describe('when control metadata is misconfigured', () => {
    beforeEach(async () => {
      const responseWithInvalidControl = {
        data: {
          group: {
            id: 'gid://gitlab/Group/1',
            name: 'Test Group',
            projectComplianceViolations: {
              nodes: [
                {
                  id: 'gid://gitlab/ComplianceViolation/1',
                  createdAt: '2025-06-08T10:00:00Z',
                  status: 'detected',
                  project: {
                    id: 'gid://gitlab/Project/1',
                    name: 'Frontend Project',
                    fullPath: 'foo/bar',
                  },
                  complianceControl: null, // Misconfigured control
                  aiAuditEventId: null,
                  auditEvent: {
                    id: 'gid://gitlab/AuditEvent/1',
                    createdAt: '2025-06-08T09:30:00Z',
                    details: '{}',
                    eventName: 'test_event',
                    entityPath: 'foo/bar',
                    entityType: 'Project',
                    targetId: '1',
                    targetDetails: 'Test target',
                    targetType: 'Test',
                    author: {
                      id: 'gid://gitlab/User/1',
                      name: 'John Doe',
                      username: 'johndoe',
                    },
                  },
                },
                {
                  id: 'gid://gitlab/ComplianceViolation/2',
                  createdAt: '2025-06-08T10:00:00Z',
                  status: 'detected',
                  project: {
                    id: 'gid://gitlab/Project/2',
                    name: 'Backend Project',
                    fullPath: 'foo/baz',
                  },
                  complianceControl: {
                    id: 'gid://gitlab/ComplianceControl/2',
                    name: null, // Misconfigured control name
                    complianceRequirement: null,
                  },
                  aiAuditEventId: null,
                  auditEvent: {
                    id: 'gid://gitlab/AuditEvent/2',
                    createdAt: '2025-06-08T09:30:00Z',
                    details: '{}',
                    eventName: 'test_event_2',
                    entityPath: 'foo/baz',
                    entityType: 'Project',
                    targetId: '1',
                    targetDetails: 'Test target 2',
                    targetType: 'Test',
                    author: {
                      id: 'gid://gitlab/User/2',
                      name: 'Jane Doe',
                      username: 'janedoe',
                    },
                  },
                },
              ],
              pageInfo: {
                hasNextPage: false,
                hasPreviousPage: false,
                startCursor: 'cursor1',
                endCursor: 'cursor2',
              },
            },
          },
        },
      };
      const mockResolver = jest.fn().mockResolvedValue(responseWithInvalidControl);
      wrapper = createComponent({ mountFn: mount, resolverMock: mockResolver });
      await waitForPromises();
    });

    describe('when complianceControl is null', () => {
      let complianceControlCell;

      beforeEach(() => {
        const firstRow = tableRows().at(0);
        complianceControlCell = firstRow.findAll('td').at(1);
      });

      it('displays "Invalid control"', () => {
        expect(complianceControlCell.text()).toContain('Invalid control');
      });
    });

    describe('when complianceControl.name is null', () => {
      let complianceControlCell;

      beforeEach(() => {
        const secondRow = tableRows().at(1);
        complianceControlCell = secondRow.findAll('td').at(1);
      });

      it('displays "Invalid control"', () => {
        expect(complianceControlCell.text()).toContain('Invalid control');
      });
    });

    it('renders the correct number of violations with invalid controls', () => {
      expect(tableRows()).toHaveLength(2);
    });
  });

  describe('status change functionality', () => {
    beforeEach(async () => {
      wrapper = createComponent({
        mountFn: mount,
        resolverMock: mockGraphQlSuccess,
        mutationMock: mockUpdateMutationSuccess,
      });
      await waitForPromises();
    });

    describe('when status is changed', () => {
      beforeEach(async () => {
        const statusDropdown = findStatusDropdown();
        statusDropdown.vm.$emit('change', 'resolved');
        await waitForPromises();
      });

      it('calls mutation', () => {
        expect(mockUpdateMutationSuccess).toHaveBeenCalledWith({
          input: {
            id: 'gid://gitlab/ComplianceViolation/1',
            status: 'RESOLVED',
          },
        });
      });
    });

    it('sets loading state during status update', async () => {
      const statusDropdown = findStatusDropdown();
      statusDropdown.vm.$emit('change', 'resolved');
      await nextTick();

      expect(statusDropdown.props('loading')).toBe(true);

      await waitForPromises();

      expect(statusDropdown.props('loading')).toBe(false);
    });

    describe('when mutation succeeds', () => {
      let showSpy;

      beforeEach(async () => {
        showSpy = jest.spyOn(wrapper.vm.$toast, 'show');
        const statusDropdown = findStatusDropdown();
        statusDropdown.vm.$emit('change', 'resolved');
        await waitForPromises();
      });

      it('shows success toast', () => {
        expect(showSpy).toHaveBeenCalledWith('Violation status updated successfully.', {
          variant: 'success',
        });
      });
    });

    describe('when mutation fails', () => {
      let showSpy;

      beforeEach(async () => {
        wrapper = createComponent({
          mountFn: mount,
          resolverMock: mockGraphQlSuccess,
          mutationMock: mockUpdateMutationError,
        });
        await waitForPromises();
        showSpy = jest.spyOn(wrapper.vm.$toast, 'show');
        const statusDropdown = findStatusDropdown();
        statusDropdown.vm.$emit('change', 'resolved');
        await waitForPromises();
      });

      it('shows error toast', () => {
        expect(showSpy).toHaveBeenCalledWith(
          'Failed to update violation status. Please try again.',
          {
            variant: 'danger',
          },
        );
      });

      it('resets loading state', () => {
        expect(wrapper.vm.isStatusUpdating).toBe(false);
      });
    });

    describe('when mutation returns errors', () => {
      let showSpy;

      beforeEach(async () => {
        const mockMutationWithErrors = jest.fn().mockResolvedValue({
          data: {
            updateProjectComplianceViolation: {
              clientMutationId: 'test-id',
              errors: ['Validation failed'],
              complianceViolation: null,
            },
          },
        });
        wrapper = createComponent({
          mountFn: mount,
          resolverMock: mockGraphQlSuccess,
          mutationMock: mockMutationWithErrors,
        });
        await waitForPromises();
        showSpy = jest.spyOn(wrapper.vm.$toast, 'show');
        const statusDropdown = findStatusDropdown();
        statusDropdown.vm.$emit('change', 'resolved');
        await waitForPromises();
      });

      it('shows error toast', () => {
        expect(showSpy).toHaveBeenCalledWith(
          'Failed to update violation status. Please try again.',
          {
            variant: 'danger',
          },
        );
      });
    });
  });

  describe('pagination', () => {
    const paginationTestCases = {
      initial: {
        hasNextPage: true,
        hasPreviousPage: false,
        startCursor: 'cursor1',
        endCursor: 'cursor2',
      },
      afterNext: {
        expectedCursor: { after: 'cursor2', before: null },
      },
      afterPrevious: {
        expectedCursor: { before: 'cursor1', after: null },
      },
    };

    const expectPaginationProps = (expectedProps) => {
      const pagination = findPagination();
      Object.entries(expectedProps).forEach(([prop, value]) => {
        expect(pagination.props(prop)).toBe(value);
      });
    };

    const expectCursorState = (expectedCursor) => {
      Object.entries(expectedCursor).forEach(([key, value]) => {
        expect(wrapper.vm.cursor[key]).toBe(value);
      });
    };

    const triggerPaginationEvent = async (event) => {
      const pagination = findPagination();
      pagination.vm.$emit(event);
      await nextTick();
    };

    beforeEach(async () => {
      const mockResolver = jest.fn().mockResolvedValue(mockViolationsResponseWithPagination);
      wrapper = createComponent({ mountFn: mount, resolverMock: mockResolver });
      await waitForPromises();
    });

    it('renders pagination component with correct initial state', () => {
      expect(findPagination().exists()).toBe(true);
      expectPaginationProps(paginationTestCases.initial);
    });

    describe('navigation', () => {
      it('handles next page navigation correctly', async () => {
        await triggerPaginationEvent('next');
        expectCursorState(paginationTestCases.afterNext.expectedCursor);
      });

      it('handles previous page navigation correctly', async () => {
        await triggerPaginationEvent('prev');
        expectCursorState(paginationTestCases.afterPrevious.expectedCursor);
      });
    });
  });

  describe('getViolationDetailsPath', () => {
    beforeEach(() => {
      wrapper = createComponent();
      // Reset mock and set default behavior
      getIdFromGraphQLId.mockReset();
      getIdFromGraphQLId.mockImplementation((id) => {
        const match = id.match(/\/(\d+)$/);
        return match ? match[1] : null;
      });
    });

    it('returns correct path for valid violation with fullPath', () => {
      const violation = {
        id: 'gid://gitlab/ComplianceViolation/123',
        project: {
          fullPath: 'group/project',
        },
      };

      const result = wrapper.vm.getViolationDetailsPath(violation);
      expect(result).toBe('/group/project/-/security/compliance_violations/123');
    });

    it('returns correct path for valid violation with path_with_namespace', () => {
      const violation = {
        id: 'gid://gitlab/ComplianceViolation/456',
        project: {
          path_with_namespace: 'group/another-project',
        },
      };

      const result = wrapper.vm.getViolationDetailsPath(violation);
      expect(result).toBe('/group/another-project/-/security/compliance_violations/456');
    });

    describe('when both fullPath and path_with_namespace exist', () => {
      let result;

      beforeEach(() => {
        const violation = {
          id: 'gid://gitlab/ComplianceViolation/789',
          project: {
            fullPath: 'group/preferred-project',
            path_with_namespace: 'group/fallback-project',
          },
        };
        result = wrapper.vm.getViolationDetailsPath(violation);
      });

      it('prefers fullPath over path_with_namespace', () => {
        expect(result).toBe('/group/preferred-project/-/security/compliance_violations/789');
      });
    });

    describe('when violation is null or undefined', () => {
      it('returns #', () => {
        expect(wrapper.vm.getViolationDetailsPath(null)).toBe('#');
        expect(wrapper.vm.getViolationDetailsPath(undefined)).toBe('#');
      });
    });

    describe('when violation.id is missing', () => {
      let result;

      beforeEach(() => {
        const violation = {
          project: {
            fullPath: 'group/project',
          },
        };
        result = wrapper.vm.getViolationDetailsPath(violation);
      });

      it('returns #', () => {
        expect(result).toBe('#');
      });
    });

    describe('when violation.project is missing', () => {
      let result;

      beforeEach(() => {
        const violation = {
          id: 'gid://gitlab/ComplianceViolation/123',
        };
        result = wrapper.vm.getViolationDetailsPath(violation);
      });

      it('returns #', () => {
        expect(result).toBe('#');
      });
    });

    describe('when both fullPath and path_with_namespace are missing', () => {
      let result;

      beforeEach(() => {
        const violation = {
          id: 'gid://gitlab/ComplianceViolation/123',
          project: {},
        };
        result = wrapper.vm.getViolationDetailsPath(violation);
      });

      it('returns #', () => {
        expect(result).toBe('#');
      });
    });

    describe('when getIdFromGraphQLId throws an error', () => {
      let result;

      beforeEach(() => {
        getIdFromGraphQLId.mockImplementation(() => {
          throw new Error('Invalid GraphQL ID');
        });
        const violation = {
          id: 'invalid-graphql-id',
          project: {
            fullPath: 'group/project',
          },
        };
        result = wrapper.vm.getViolationDetailsPath(violation);
      });

      it('returns #', () => {
        expect(result).toBe('#');
      });
    });

    describe('when getIdFromGraphQLId returns null or empty', () => {
      let result;

      beforeEach(() => {
        getIdFromGraphQLId.mockReturnValue(null);
        const violation = {
          id: 'gid://gitlab/ComplianceViolation/123',
          project: {
            fullPath: 'group/project',
          },
        };
        result = wrapper.vm.getViolationDetailsPath(violation);
      });

      it('returns #', () => {
        expect(result).toBe('#');
      });
    });
  });

  describe('getProjectPath', () => {
    beforeEach(() => {
      wrapper = createComponent();
    });

    it('returns correct path for project with fullPath', () => {
      const project = {
        fullPath: 'group/project',
      };

      const result = wrapper.vm.getProjectPath(project);
      expect(result).toBe('/group/project');
    });

    it('returns correct path for project with path_with_namespace', () => {
      const project = {
        path_with_namespace: 'group/another-project',
      };

      const result = wrapper.vm.getProjectPath(project);
      expect(result).toBe('/group/another-project');
    });

    describe('when both fullPath and path_with_namespace exist', () => {
      let project;
      let result;

      beforeEach(() => {
        project = {
          fullPath: 'group/preferred-project',
          path_with_namespace: 'group/fallback-project',
        };
        result = wrapper.vm.getProjectPath(project);
      });

      it('prefers fullPath over path_with_namespace', () => {
        expect(result).toBe('/group/preferred-project');
      });
    });

    describe('when project is null or undefined', () => {
      it('returns #', () => {
        expect(wrapper.vm.getProjectPath(null)).toBe('#');
        expect(wrapper.vm.getProjectPath(undefined)).toBe('#');
      });
    });

    describe('when both fullPath and path_with_namespace are missing', () => {
      let result;

      beforeEach(() => {
        const project = {};
        result = wrapper.vm.getProjectPath(project);
      });

      it('returns #', () => {
        expect(result).toBe('#');
      });
    });
  });

  describe('getComplianceControlTitle', () => {
    beforeEach(() => {
      wrapper = createComponent();
    });

    describe('when control name matches', () => {
      let result;

      beforeEach(() => {
        const control = {
          name: 'scanner_sast_running',
        };
        result = wrapper.vm.getComplianceControlTitle(control);
      });

      it('returns linkTitle from statusesInfo', () => {
        expect(result).toBe(statusesInfo.scanner_sast_running.title || 'scanner_sast_running');
      });
    });

    it('returns linkTitle for known control names', () => {
      const control = {
        name: 'minimum_approvals_required_1',
      };

      const result = wrapper.vm.getComplianceControlTitle(control);
      expect(result).toBe(
        statusesInfo.minimum_approvals_required_1.title || 'minimum_approvals_required_1',
      );
    });

    describe('when control name not found in statusesInfo', () => {
      let control;
      let result;

      beforeEach(() => {
        control = {
          name: 'unknown_control_name',
        };
        result = wrapper.vm.getComplianceControlTitle(control);
      });

      it('returns formatted name', () => {
        expect(result).toBe('Unknown control name');
      });
    });

    describe('when control is null or undefined', () => {
      it('returns "Invalid control"', () => {
        expect(wrapper.vm.getComplianceControlTitle(null)).toBe('Invalid control');
        expect(wrapper.vm.getComplianceControlTitle(undefined)).toBe('Invalid control');
      });
    });

    describe('when control.name is missing', () => {
      let control;
      let result;

      beforeEach(() => {
        control = {};
        result = wrapper.vm.getComplianceControlTitle(control);
      });

      it('returns "Invalid control"', () => {
        expect(result).toBe('Invalid control');
      });
    });

    describe('when control.name is null', () => {
      let control;
      let result;

      beforeEach(() => {
        control = {
          name: null,
        };
        result = wrapper.vm.getComplianceControlTitle(control);
      });

      it('returns "Invalid control"', () => {
        expect(result).toBe('Invalid control');
      });
    });

    describe('when control.name is undefined', () => {
      let control;
      let result;

      beforeEach(() => {
        control = {
          name: undefined,
        };
        result = wrapper.vm.getComplianceControlTitle(control);
      });

      it('returns "Invalid control"', () => {
        expect(result).toBe('Invalid control');
      });
    });

    describe('when control.name is an empty string', () => {
      let control;
      let result;

      beforeEach(() => {
        control = {
          name: '',
        };
        result = wrapper.vm.getComplianceControlTitle(control);
      });

      it('returns "Invalid control"', () => {
        expect(result).toBe('Invalid control');
      });
    });

    it('handles edge cases in statusesInfo structure', () => {
      const control = {
        name: 'default_branch_protected',
      };

      const result = wrapper.vm.getComplianceControlTitle(control);
      expect(result).toBe(
        statusesInfo.default_branch_protected?.title || 'default_branch_protected',
      );
    });

    it('handles statusInfo with null/undefined fixes', () => {
      const control = { name: 'test_control_null_fixes' };

      statusesInfo.test_control_null_fixes = {
        description: 'Test control',
        fixes: null,
      };

      const result = wrapper.vm.getComplianceControlTitle(control);
      expect(result).toBe('Test control null fixes');
    });

    it('handles statusInfo with empty fixes array', () => {
      const control = { name: 'test_control_empty_fixes' };

      statusesInfo.test_control_empty_fixes = {
        description: 'Test control',
        fixes: [],
      };

      const result = wrapper.vm.getComplianceControlTitle(control);
      expect(result).toBe('Test control empty fixes');
    });

    it('handles statusInfo with fixes[0] but no linkTitle', () => {
      const control = { name: 'test_control_no_link_title' };

      statusesInfo.test_control_no_link_title = {
        description: 'Test control',
        fixes: [
          {
            title: 'Fix title',
            description: 'Fix description',
          },
        ],
      };

      const result = wrapper.vm.getComplianceControlTitle(control);
      expect(result).toBe('Test control no link title');
    });

    it('handles statusInfo with title as null', () => {
      const control = { name: 'test_control_null_link_title' };

      statusesInfo.test_control_null_link_title = {
        description: 'Test control',
        fixes: [
          {
            title: 'Fix title',
            description: 'Fix description',
            linkTitle: null,
          },
        ],
      };

      const result = wrapper.vm.getComplianceControlTitle(control);
      expect(result).toBe('Test control null link title');
    });
  });

  describe('getAuditEventTitle', () => {
    beforeEach(() => {
      wrapper = createComponent();
    });

    describe('when custom message is available', () => {
      let result;

      beforeEach(() => {
        const auditEvent = {
          eventName: 'some_event',
          targetType: 'control',
          targetDetails: 'MergeRequest',
          details: JSON.stringify({
            target_details: 'Control',
            custom_message: 'Thing happened',
          }),
        };
        result = wrapper.vm.getAuditEventTitle(auditEvent);
      });

      it('returns with custom message', () => {
        expect(result).toBe('MergeRequest : Thing happened');
      });
    });

    describe('when custom message not available', () => {
      let result;

      beforeEach(() => {
        const auditEvent = {
          eventName: 'some_event',
          targetType: 'control',
          targetDetails: 'MergeRequest',
          details: JSON.stringify({
            target_details: 'Control',
            entity_path: '/group1/project1',
          }),
        };
        result = wrapper.vm.getAuditEventTitle(auditEvent);
      });

      it('returns with event name', () => {
        expect(result).toBe('MergeRequest : some_event');
      });
    });

    describe('when no specific details are available', () => {
      let result;

      beforeEach(() => {
        const auditEvent = {
          details: JSON.stringify({}),
        };
        result = wrapper.vm.getAuditEventTitle(auditEvent);
      });

      it('returns generic audit event', () => {
        expect(result).toBe('Generic Audit event');
      });
    });

    describe('when audit event is null', () => {
      let result;

      beforeEach(() => {
        result = wrapper.vm.getAuditEventTitle(null);
      });

      it('returns empty string', () => {
        expect(result).toBe('');
      });
    });
  });

  describe('getAuditEventAuthor', () => {
    beforeEach(() => {
      wrapper = createComponent();
    });

    describe('when author name is available', () => {
      let result;

      beforeEach(() => {
        result = wrapper.vm.getAuditEventAuthor({
          author: { name: 'Jane Smith', username: 'foobar' },
        });
      });

      it('returns author name from author object', () => {
        expect(result).toBe('By Jane Smith');
      });
    });

    describe('when author name is null', () => {
      let result;

      beforeEach(() => {
        result = wrapper.vm.getAuditEventAuthor({
          author: { name: null, username: 'foobar' },
        });
      });

      it('returns author username from author object', () => {
        expect(result).toBe('By foobar');
      });
    });

    describe('when no author information is available', () => {
      let result;

      beforeEach(() => {
        const auditEvent = {};
        result = wrapper.vm.getAuditEventAuthor(auditEvent);
      });

      it('returns unknown author', () => {
        expect(result).toBe('Unknown author');
      });
    });

    describe('when audit event is null', () => {
      let result;

      beforeEach(() => {
        result = wrapper.vm.getAuditEventAuthor(null);
      });

      it('returns empty string', () => {
        expect(result).toBe('');
      });
    });
  });

  describe('when violation has no audit event', () => {
    beforeEach(() => {
      const responseWithoutAuditEvent = {
        data: {
          group: {
            id: 'gid://gitlab/Group/1',
            name: 'Test Group',
            projectComplianceViolations: {
              nodes: [
                {
                  id: 'gid://gitlab/ComplianceViolation/1',
                  createdAt: '2025-06-08T10:00:00Z',
                  status: 'detected',
                  project: {
                    id: 'gid://gitlab/Project/1',
                    name: 'Frontend Project',
                    fullPath: 'foo/bar',
                  },
                  complianceControl: {
                    id: 'gid://gitlab/ComplianceControl/1',
                    name: 'default_branch_protected',
                    complianceRequirement: {
                      id: 'gid://gitlab/ComplianceRequirement/1',
                      name: 'Code Review Requirement',
                      framework: {
                        id: 'gid://gitlab/ComplianceFramework/1',
                        name: 'SOX Framework',
                        color: '#1f75cb',
                        default: false,
                        description: 'Sarbanes-Oxley compliance framework',
                      },
                    },
                  },
                  aiAuditEventId: null,
                  auditEvent: null,
                },
              ],
              pageInfo: {
                hasNextPage: false,
                hasPreviousPage: false,
                startCursor: 'cursor1',
                endCursor: 'cursor1',
              },
            },
          },
        },
      };

      const mockResolver = jest.fn().mockResolvedValue(responseWithoutAuditEvent);
      wrapper = createComponent({ mountFn: mount, resolverMock: mockResolver });
    });

    it('renders no audit event message', async () => {
      await waitForPromises();
      expect(tableRows()).toHaveLength(1);

      const firstRow = tableRows().at(0);
      expect(firstRow.text()).toContain('No audit event available');
    });
  });

  describe('when the violation was raised from an AI audit event', () => {
    const mountWithAuditEvent = (auditEvent) => {
      const responseWithAiAuditEvent = {
        data: {
          group: {
            id: 'gid://gitlab/Group/1',
            name: 'Test Group',
            projectComplianceViolations: {
              nodes: [
                {
                  id: 'gid://gitlab/ComplianceViolation/1',
                  createdAt: '2025-06-08T10:00:00Z',
                  status: 'detected',
                  project: {
                    id: 'gid://gitlab/Project/1',
                    name: 'Frontend Project',
                    fullPath: 'foo/bar',
                  },
                  complianceControl: {
                    id: 'gid://gitlab/ComplianceControl/1',
                    name: 'delete_tools_require_approval',
                    complianceRequirement: {
                      id: 'gid://gitlab/ComplianceRequirement/1',
                      name: 'Agent oversight',
                      framework: {
                        id: 'gid://gitlab/ComplianceFramework/1',
                        name: 'EU AI Act',
                        color: '#1f75cb',
                        default: false,
                        description: 'EU AI Act framework',
                      },
                    },
                  },
                  aiAuditEventId: '71632fbb-5429-4345-9a2f-28c4e156f635',
                  auditEvent: {
                    id: 'gid://gitlab/AuditEvents::AiAuditEvent/71632fbb-5429-4345-9a2f-28c4e156f635',
                    createdAt: '2025-06-08T10:00:00Z',
                    details: null,
                    eventName: null,
                    entityType: 'Project',
                    author: null,
                    ...auditEvent,
                  },
                },
              ],
              pageInfo: {
                hasNextPage: false,
                hasPreviousPage: false,
                startCursor: 'cursor1',
                endCursor: 'cursor1',
              },
            },
          },
        },
      };

      const mockResolver = jest.fn().mockResolvedValue(responseWithAiAuditEvent);
      wrapper = createComponent({ mountFn: mount, resolverMock: mockResolver });
    };

    const findAiAuditEventCell = () =>
      tableRows().at(0).find('[data-testid="ai-audit-event-cell"]');

    describe('from a GitLab Duo session', () => {
      beforeEach(() => {
        mountWithAuditEvent({
          targetId: '762',
          targetDetails: 'Agent session 762',
          targetType: 'Ai::DuoWorkflows::Workflow',
        });
      });

      it('names the AI audit event and its agent session, not an author', async () => {
        await waitForPromises();

        expect(findAiAuditEventCell().text()).toContain('AI audit event');
        expect(findAiAuditEventCell().text()).toContain('Agent session 762');
        expect(tableRows().at(0).text()).not.toContain('Unknown author');
        expect(tableRows().at(0).text()).not.toContain('null');
      });
    });

    describe('from an external agent session', () => {
      beforeEach(() => {
        mountWithAuditEvent({
          targetId: '57',
          targetDetails: 'External agent session',
          targetType: 'Ai::Governance::Session',
        });
      });

      it('names the kind of session, whose own ID the violation does not record', async () => {
        await waitForPromises();

        expect(findAiAuditEventCell().text()).toContain('External agent session');
        expect(findAiAuditEventCell().text()).not.toContain('Agent session 57');
      });
    });
  });
});
