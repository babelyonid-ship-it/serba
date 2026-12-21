import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlDisclosureDropdown, GlFilteredSearch } from '@gitlab/ui';
import FiltersBar, {
  FILTERS,
} from 'ee/compliance_dashboard/components/standards_adherence_report/components/filters_bar/filters_bar.vue';
import { GROUP_BY } from 'ee/compliance_dashboard/components/standards_adherence_report/constants';
import complianceFrameworksInGroupQuery from 'ee/compliance_dashboard/components/standards_adherence_report/graphql/queries/compliance_frameworks_in_group.query.graphql';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';

Vue.use(VueApollo);

const defaultFrameworks = [
  {
    id: 'gid://gitlab/ComplianceManagement::Framework/1',
    name: 'SOC 2',
    description: 'Service Organization Control 2 compliance framework',
    color: '#6699cc',
    default: true,
    complianceRequirements: {
      nodes: [
        {
          id: 'gid://gitlab/ComplianceManagement::Requirement/101',
          name: 'Security Monitoring',
          description: 'Continuous monitoring of security events',
        },
        {
          id: 'gid://gitlab/ComplianceManagement::Requirement/102',
          name: 'Access Control',
          description: 'Policies and procedures for managing access',
        },
      ],
    },
  },
  {
    id: 'gid://gitlab/ComplianceManagement::Framework/2',
    name: 'GDPR',
    description: 'General Data Protection Regulation compliance framework',
    color: '#ff9900',
    default: false,
    complianceRequirements: {
      nodes: [
        {
          id: 'gid://gitlab/ComplianceManagement::Requirement/201',
          name: 'Data Protection',
          description: 'Measures to protect personal data',
        },
        {
          id: 'gid://gitlab/ComplianceManagement::Requirement/202',
          name: 'Data Subject Rights',
          description: 'Processes to handle data subject requests',
        },
        {
          id: 'gid://gitlab/ComplianceManagement::Requirement/203',
          name: 'Breach Notification',
          description: 'Procedures for data breach notification',
        },
      ],
    },
  },
  {
    id: 'gid://gitlab/ComplianceManagement::Framework/3',
    name: 'HIPAA',
    description: 'Health Insurance Portability and Accountability Act framework',
    color: '#33cc66',
    default: false,
    complianceRequirements: {
      nodes: [
        {
          id: 'gid://gitlab/ComplianceManagement::Requirement/301',
          name: 'PHI Security',
          description: 'Protection of personal health information',
        },
        {
          id: 'gid://gitlab/ComplianceManagement::Requirement/302',
          name: 'Audit Controls',
          description: 'Implementation of audit controls',
        },
      ],
    },
  },
];

const createComplianceFrameworksInNamespaceMock = (nodes = defaultFrameworks) => ({
  data: {
    namespace: {
      id: 'gid://gitlab/Group/123',
      name: 'Example Group',
      complianceFrameworks: {
        nodes,
      },
    },
  },
});

describe('FiltersBar', () => {
  let wrapper;

  const createComponent = ({
    props = {},
    mountFn = shallowMountExtended,
    requestHandlers = [],
  } = {}) => {
    const apolloProvider = createMockApollo(requestHandlers);

    wrapper = mountFn(FiltersBar, {
      apolloProvider,
      propsData: {
        groupPath: 'group/path',
        ...props,
      },
    });

    return wrapper;
  };

  const findDisclosureDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findFilteredSearch = () => wrapper.findComponent(GlFilteredSearch);
  const findDropdownLabel = () => wrapper.findByTestId('dropdown-label');

  describe('rendering', () => {
    describe('when frameworks is empty', () => {
      beforeEach(() => {
        createComponent({
          requestHandlers: [
            [
              complianceFrameworksInGroupQuery,
              jest.fn().mockResolvedValue(createComplianceFrameworksInNamespaceMock([])),
            ],
          ],
        });
      });

      it('does not render anything', () => {
        expect(wrapper.text()).toBe('');
      });
    });

    describe('when frameworks are loaded', () => {
      beforeEach(async () => {
        createComponent({
          requestHandlers: [
            [
              complianceFrameworksInGroupQuery,
              jest.fn().mockResolvedValue(createComplianceFrameworksInNamespaceMock()),
            ],
          ],
        });
        await waitForPromises();
      });

      it('renders the filters bar', () => {
        expect(wrapper.exists()).toBe(true);
      });
    });

    describe('when withGroupBy is false', () => {
      beforeEach(async () => {
        createComponent({
          props: { withGroupBy: false },
          requestHandlers: [
            [
              complianceFrameworksInGroupQuery,
              jest.fn().mockResolvedValue(createComplianceFrameworksInNamespaceMock()),
            ],
          ],
        });
        await waitForPromises();
      });

      it('does not show the group-by dropdown', () => {
        expect(findDropdownLabel().exists()).toBe(false);
      });
    });

    describe('when withGroupBy is true', () => {
      beforeEach(async () => {
        createComponent({
          props: { withGroupBy: true },
          requestHandlers: [
            [
              complianceFrameworksInGroupQuery,
              jest.fn().mockResolvedValue(createComplianceFrameworksInNamespaceMock()),
            ],
          ],
        });
        await waitForPromises();
      });

      it('shows the group-by dropdown', () => {
        expect(findDropdownLabel().exists()).toBe(true);
      });
    });
  });

  describe('computed properties behavior', () => {
    let complianceFrameworksHandler;

    beforeEach(() => {
      complianceFrameworksHandler = jest
        .fn()
        .mockResolvedValue(createComplianceFrameworksInNamespaceMock());
    });

    describe('when withProjects is false', () => {
      let projectsItem;

      beforeEach(async () => {
        createComponent({
          props: { withProjects: false, withGroupBy: true },
          requestHandlers: [[complianceFrameworksInGroupQuery, complianceFrameworksHandler]],
        });
        await waitForPromises();
        projectsItem = findDisclosureDropdown()
          .props('items')
          .find((item) => item.value === GROUP_BY.PROJECTS);
      });

      it('computes dropdownItems without projects', () => {
        expect(projectsItem).toBeUndefined();
      });
    });

    describe('when withProjects is true', () => {
      let projectsItem;

      beforeEach(async () => {
        createComponent({
          props: { withProjects: true, withGroupBy: true },
          requestHandlers: [[complianceFrameworksInGroupQuery, complianceFrameworksHandler]],
          mountFn: mountExtended,
        });
        await waitForPromises();
        projectsItem = findDisclosureDropdown()
          .props('items')
          .find((item) => item.value === GROUP_BY.PROJECTS);
      });

      it('computes dropdownItems with projects', () => {
        expect(projectsItem).toBeDefined();
      });
    });

    it('correctly filters tokens based on groupBy prop', async () => {
      createComponent({
        props: { groupBy: GROUP_BY.FRAMEWORKS },
        requestHandlers: [[complianceFrameworksInGroupQuery, complianceFrameworksHandler]],
        mountFn: mountExtended,
      });

      await waitForPromises();

      const availableTokens = findFilteredSearch().props('availableTokens');
      const frameworkToken = availableTokens.find(
        (token) => token.type === FILTERS[GROUP_BY.FRAMEWORKS],
      );

      expect(frameworkToken).toBeUndefined();
    });
  });

  describe('event handling', () => {
    let complianceFrameworksHandler;

    beforeEach(() => {
      complianceFrameworksHandler = jest
        .fn()
        .mockResolvedValue(createComplianceFrameworksInNamespaceMock());
    });

    describe('when a group is selected', () => {
      beforeEach(async () => {
        createComponent({
          props: { withGroupBy: true },
          requestHandlers: [[complianceFrameworksInGroupQuery, complianceFrameworksHandler]],
        });
        await waitForPromises();
        findDisclosureDropdown().vm.$emit('action', { value: GROUP_BY.REQUIREMENTS });
      });

      it('emits `update:group-by`', () => {
        expect(wrapper.emitted('update:group-by')[0]).toEqual([GROUP_BY.REQUIREMENTS]);
      });
    });

    describe('when filters are submitted', () => {
      beforeEach(async () => {
        createComponent({
          requestHandlers: [[complianceFrameworksInGroupQuery, complianceFrameworksHandler]],
        });
        await waitForPromises();
        const filterValue = [{ type: FILTERS[GROUP_BY.REQUIREMENTS], value: { data: 'req-1' } }];
        findFilteredSearch().vm.$emit('submit', filterValue);
      });

      it('emits update:filters', () => {
        expect(wrapper.emitted('update:filters')[0]).toEqual([
          { [FILTERS[GROUP_BY.REQUIREMENTS]]: 'req-1' },
        ]);
      });
    });

    describe('when filters are cleared', () => {
      beforeEach(async () => {
        createComponent({
          requestHandlers: [[complianceFrameworksInGroupQuery, complianceFrameworksHandler]],
        });
        await waitForPromises();
        findFilteredSearch().vm.$emit('clear');
      });

      it('emits empty object', () => {
        expect(wrapper.emitted('update:filters')[0]).toEqual([{}]);
      });
    });

    describe('when frameworks are loaded', () => {
      beforeEach(async () => {
        createComponent({
          requestHandlers: [[complianceFrameworksInGroupQuery, complianceFrameworksHandler]],
        });
        await waitForPromises();
      });

      it('emits load event', () => {
        expect(wrapper.emitted('load')).toBeDefined();
      });
    });

    describe('when groupBy changes', () => {
      let lastEmit;

      beforeEach(async () => {
        createComponent({
          props: { groupBy: GROUP_BY.FRAMEWORKS, withGroupBy: true },
          requestHandlers: [[complianceFrameworksInGroupQuery, complianceFrameworksHandler]],
        });
        await waitForPromises();
        const filterValue = [
          { type: FILTERS[GROUP_BY.REQUIREMENTS], value: { data: 'req-1' } },
          { type: FILTERS[GROUP_BY.PROJECTS], value: { data: 'project-1' } },
        ];
        findFilteredSearch().vm.$emit('submit', filterValue);
        findDisclosureDropdown().vm.$emit('action', { value: GROUP_BY.REQUIREMENTS });
        await nextTick();
        lastEmit = wrapper.emitted('update:filters').pop();
      });

      it('filters selectedTokens', () => {
        expect(lastEmit[0]).toEqual({
          [FILTERS[GROUP_BY.PROJECTS]]: 'project-1',
        });
      });
    });
  });

  describe('apollo integration', () => {
    it('calls query with correct variables', async () => {
      const complianceFrameworksHandler = jest
        .fn()
        .mockResolvedValue(createComplianceFrameworksInNamespaceMock());

      createComponent({
        props: { groupPath: 'test/group' },
        requestHandlers: [[complianceFrameworksInGroupQuery, complianceFrameworksHandler]],
      });

      await waitForPromises();

      expect(complianceFrameworksHandler).toHaveBeenCalledWith({
        fullPath: 'test/group',
      });
    });

    it('extracts requirements from frameworks response', async () => {
      createComponent({
        requestHandlers: [
          [
            complianceFrameworksInGroupQuery,
            jest.fn().mockResolvedValue(createComplianceFrameworksInNamespaceMock()),
          ],
        ],
        mountFn: mountExtended,
      });

      await waitForPromises();

      const requirementToken = findFilteredSearch()
        .props('availableTokens')
        .find((t) => t.type === FILTERS[GROUP_BY.REQUIREMENTS]);

      const mockRequirementNames = defaultFrameworks.flatMap((f) =>
        f.complianceRequirements.nodes.map((r) => r.name),
      );
      expect(requirementToken.requirements.map((r) => r.name)).toStrictEqual(mockRequirementNames);
    });
  });
});
