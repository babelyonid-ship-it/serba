import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlIntersperse, GlLink, GlSkeletonLoader } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { TYPENAME_AI_DUO_WORKFLOW } from '~/graphql_shared/constants';
import { convertToGraphQLId } from '~/graphql_shared/utils';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import AgentFlowDetailsPanel from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_details_panel.vue';
import AgentFlowTriggeredUser from 'ee/ai/duo_agents_platform/components/common/agent_flow_triggered_user.vue';
import AgentFlowDetailsSectionRow from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_details_section_row.vue';
import getAgentFlow from 'ee/ai/duo_agents_platform/graphql/queries/get_agent_flow.query.graphql';
import { mockUser1, mockProject, mockProjectWithoutNamespace } from 'ee_jest/ai/mocks';
import { buildAgentFlowResponse } from 'ee_jest/ai/duo_agents_platform/components/common/mock';

Vue.use(VueApollo);

describe('AgentFlowDetailsPanel', () => {
  let wrapper;

  const sessionId = '42';
  const sessionUrl = '/gitlab-org/test-project/-/automate/agent-sessions/42';

  const createComponent = ({
    props = {},
    provide = {},
    agentFlow = { webPath: sessionUrl },
  } = {}) => {
    const apolloProvider = createMockApollo();

    if (agentFlow) {
      apolloProvider.clients.defaultClient.writeQuery({
        query: getAgentFlow,
        variables: { workflowId: convertToGraphQLId(TYPENAME_AI_DUO_WORKFLOW, sessionId) },
        data: buildAgentFlowResponse(agentFlow),
      });
    }

    wrapper = shallowMountExtended(AgentFlowDetailsPanel, {
      apolloProvider,
      provide: { glFeatures: {}, ...provide },
      propsData: {
        isLoading: false,
        agentFlowDefinition: 'software_development',
        aiCatalogItemPath: '',
        project: mockProject,
        user: mockUser1,
        createdAt: '2023-01-01T00:00:00Z',
        updatedAt: '2024-01-01T00:00:00Z',
        allExecutorUrls: ['https://gitlab.com/gitlab-org/gitlab/-/jobs/456'],
        sessionId,
        ...props,
      },
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
      stubs: {
        GlSkeletonLoader: stubComponent(GlSkeletonLoader),
        AgentFlowTriggeredUser: stubComponent(AgentFlowTriggeredUser),
        AgentFlowDetailsSectionRow,
      },
    });

    return waitForPromises();
  };

  const findSections = () => wrapper.findAllByTestId('session-details-section');
  const findSkeletonLoaders = () => wrapper.findAllComponents(GlSkeletonLoader);
  const findRow = (label) => wrapper.findByTestId(`row-${label}`);
  const findRowValue = (label) => findRow(label).find('[data-testid="detail-value"]');
  const findTriggeredUser = () => wrapper.findComponent(AgentFlowTriggeredUser);
  const findLocationItems = (label = 'Project') =>
    findRowValue(label).findAll('[data-testid="location-item"]');
  const findModelBadge = () => wrapper.findByTestId('model-badge');
  const findCiJobsRow = (count) => findRowValue(count === 1 ? 'CI job' : 'CI jobs');
  const findJobIntersperse = (count = 2) => findCiJobsRow(count).findComponent(GlIntersperse);

  describe('sections', () => {
    beforeEach(() => createComponent());

    it('renders the Identity, Execution, and Additional details sections as sidebar items', () => {
      expect(findSections().wrappers.map((section) => section.find('h2').text())).toEqual([
        'Identity',
        'Execution',
        'Additional details',
      ]);
      findSections().wrappers.forEach((section) => {
        expect(section.classes()).toContain('gl-detail-layout-sidebar-item');
      });
    });

    it('drops the separator above the second section once the sections sit in two columns', () => {
      expect(findSections().at(1).classes()).toEqual(
        expect.arrayContaining(['@sm:!gl-border-t-0', '@sm:!gl-pt-0']),
      );
      expect(findSections().at(2).classes()).not.toContain('@sm:!gl-border-t-0');
    });
  });

  describe('when isLoading is true', () => {
    beforeEach(() => createComponent({ props: { isLoading: true } }));

    it('renders a skeleton loader for each row instead of the detail value', () => {
      expect(findSkeletonLoaders().length).toBeGreaterThan(0);
      expect(wrapper.findAll('[data-testid="detail-value"]')).toHaveLength(0);
    });

    it('renders each skeleton loader as a single line', () => {
      findSkeletonLoaders().wrappers.forEach((loader) => {
        expect(loader.props('lines')).toBe(1);
      });
    });
  });

  describe('when isLoading is false', () => {
    beforeEach(() => createComponent({ props: { isLoading: false } }));

    it('renders detail values and no skeleton loaders', () => {
      expect(findSkeletonLoaders()).toHaveLength(0);
      expect(wrapper.findAll('[data-testid="detail-value"]').length).toBeGreaterThan(0);
    });
  });

  describe('Identity section', () => {
    describe('with default props', () => {
      beforeEach(() => createComponent({}));

      it('renders the session ID as a link to the session URL', () => {
        const link = findRowValue('Session').findComponent(GlLink);
        expect(link.text()).toBe('42');
        expect(link.attributes('href')).toBe(
          '/gitlab-org/test-project/-/automate/agent-sessions/42',
        );
      });

      it('renders the session icon', () => {
        expect(findRowValue('Session').findComponent({ name: 'GlIcon' }).props('name')).toBe(
          'session-ai',
        );
      });

      it('renders the flow name derived from agentFlowDefinition', () => {
        expect(findRowValue('Flow').text()).toContain('software_development');
      });

      it('renders the flow name as plain text', () => {
        expect(findRowValue('Flow').findComponent(GlLink).exists()).toBe(false);
      });

      it('renders the group and project as links in one Project row', () => {
        expect(findRowValue('Project').findComponent(GlIntersperse).attributes('separator')).toBe(
          ' / ',
        );
        expect(
          findLocationItems().wrappers.map((item) => [item.text(), item.attributes('href')]),
        ).toEqual([
          ['gitlab-org', '/gitlab-org'],
          ['Test Project', '/gitlab-org/test-project'],
        ]);
        expect(findRow('Group').exists()).toBe(false);
      });

      it('renders the project icon', () => {
        expect(findRowValue('Project').findComponent({ name: 'GlIcon' }).props('name')).toBe(
          'project',
        );
      });

      it('renders the row labels in semibold', () => {
        expect(findRow('Project').find('dt').classes()).toContain('gl-font-semibold');
      });
    });

    describe('when project has no paths', () => {
      beforeEach(() => createComponent({ props: { project: { name: 'Test Project' } } }));

      it('renders the project name as plain text', () => {
        const project = findLocationItems().wrappers.find((item) => item.text() === 'Test Project');

        expect(project.element.tagName).toBe('SPAN');
      });
    });

    describe('when aiCatalogItemPath is provided', () => {
      beforeEach(() =>
        createComponent({ props: { aiCatalogItemPath: '/explore/ai-catalog/flows/1799' } }),
      );

      it('renders the flow name as a link to the catalog item', () => {
        const link = findRowValue('Flow').findComponent(GlLink);
        expect(link.text()).toBe('software_development');
        expect(link.attributes('href')).toBe('/explore/ai-catalog/flows/1799');
      });
    });

    describe('when project has no name', () => {
      beforeEach(() => createComponent({ props: { project: {} } }));

      it('renders None', () => {
        expect(findRowValue('Project').text()).toContain('None');
      });

      it('renders the project icon', () => {
        expect(findRowValue('Project').findComponent({ name: 'GlIcon' }).props('name')).toBe(
          'project',
        );
      });
    });

    describe('when project has no namespace', () => {
      beforeEach(() => createComponent({ props: { project: mockProjectWithoutNamespace } }));

      it('renders only the project', () => {
        expect(findLocationItems().wrappers.map((item) => item.text())).toEqual(['Test Project']);
      });
    });

    describe('when the page query has not written the session to the cache yet', () => {
      beforeEach(() => createComponent({ props: { project: {} }, agentFlow: null }));

      it('renders the session ID as plain text', () => {
        expect(findRowValue('Session').findComponent(GlLink).exists()).toBe(false);
        expect(findRowValue('Session').text()).toContain('42');
      });

      it('renders None for the project', () => {
        expect(findRowValue('Project').text()).toContain('None');
      });
    });

    describe('when the session belongs to a group', () => {
      const groupSessionUrl = '/groups/gitlab-duo/-/automate/agent-sessions/42';
      const groupAgentFlow = {
        webPath: groupSessionUrl,
        project: null,
        namespace: { id: 'gid://gitlab/Group/9', name: 'gitlab-duo', webPath: '/gitlab-duo' },
      };

      describe('when dapGroupSessionLinks is disabled', () => {
        beforeEach(() => createComponent({ props: { project: {} }, agentFlow: groupAgentFlow }));

        it('renders the session ID as plain text', () => {
          expect(findRowValue('Session').findComponent(GlLink).exists()).toBe(false);
          expect(findRowValue('Session').text()).toContain('42');
        });

        it('renders the session group as a link in a Group row', () => {
          const [link] = findLocationItems('Group').wrappers;

          expect(findLocationItems('Group')).toHaveLength(1);
          expect(link.text()).toBe('gitlab-duo');
          expect(link.attributes('href')).toBe('/gitlab-duo');
          expect(findRowValue('Group').findComponent({ name: 'GlIcon' }).props('name')).toBe(
            'group',
          );
        });
      });

      describe('when dapGroupSessionLinks is enabled', () => {
        beforeEach(() =>
          createComponent({
            props: { project: {} },
            agentFlow: groupAgentFlow,
            provide: { glFeatures: { dapGroupSessionLinks: true } },
          }),
        );

        it('renders the session ID as a link to the group session URL', () => {
          expect(findRowValue('Session').findComponent(GlLink).attributes('href')).toBe(
            groupSessionUrl,
          );
        });
      });
    });
  });

  describe('Execution section', () => {
    beforeEach(() => createComponent({}));

    it('renders AgentFlowTriggeredUser with the user full name', () => {
      expect(findTriggeredUser().props()).toMatchObject({
        user: mockUser1,
        fullName: true,
        bold: false,
        avatarSize: 24,
      });
    });

    it('renders the started timestamp bound to the ISO string', () => {
      expect(findRowValue('Started').findComponent(TimeAgoTooltip).props('time')).toBe(
        '2023-01-01T00:00:00Z',
      );
    });

    it('renders the last updated timestamp bound to the ISO string', () => {
      expect(findRowValue('Last updated').findComponent(TimeAgoTooltip).props('time')).toBe(
        '2024-01-01T00:00:00Z',
      );
    });

    describe('when createdAt is empty', () => {
      beforeEach(() => createComponent({ props: { createdAt: '' } }));

      it('does not render the started row', () => {
        expect(findRow('Started').exists()).toBe(false);
      });
    });

    describe('when updatedAt is empty', () => {
      beforeEach(() => createComponent({ props: { updatedAt: '' } }));

      it('does not render the last updated row', () => {
        expect(findRow('Last updated').exists()).toBe(false);
      });
    });
  });

  describe('Additional details section', () => {
    describe('CI jobs', () => {
      describe('when one executor URL is provided', () => {
        beforeEach(() => createComponent({}));

        it('renders the singular CI job label', () => {
          expect(findCiJobsRow(1).exists()).toBe(true);
        });

        it('renders job link inside GlIntersperse', () => {
          expect(findJobIntersperse(1).exists()).toBe(true);
          const link = findJobIntersperse(1).findComponent(GlLink);
          expect(link.text()).toBe('456');
          expect(link.attributes('href')).toBe('https://gitlab.com/gitlab-org/gitlab/-/jobs/456');
        });

        it('renders the raw runner output hint', () => {
          expect(findCiJobsRow(1).text()).toContain('Raw runner output');
        });
      });

      describe('when multiple executor URLs are provided', () => {
        beforeEach(() =>
          createComponent({
            props: {
              allExecutorUrls: ['https://gitlab.com/-/jobs/123', 'https://gitlab.com/-/jobs/456'],
            },
          }),
        );

        it('renders the plural CI jobs label', () => {
          expect(findCiJobsRow(2).exists()).toBe(true);
        });

        it('renders all job links inside GlIntersperse', () => {
          const links = findJobIntersperse(2).findAllComponents(GlLink);
          expect(links).toHaveLength(2);
          expect(links.at(0).text()).toBe('123');
          expect(links.at(1).text()).toBe('456');
        });
      });

      describe('when allExecutorUrls is empty', () => {
        beforeEach(() => createComponent({ props: { allExecutorUrls: [] } }));

        it('renders None', () => {
          expect(findCiJobsRow(0).text()).toContain('None');
        });

        it('does not render GlIntersperse', () => {
          expect(findJobIntersperse(0).exists()).toBe(false);
        });

        it('renders the raw runner output caption', () => {
          expect(findCiJobsRow(0).text()).toContain('Raw runner output');
        });
      });

      describe('when the session is read-only', () => {
        beforeEach(() =>
          createComponent({ props: { allExecutorUrls: [], isReadOnlySession: true } }),
        );

        it('renders `Not applicable` without the raw runner output caption', () => {
          expect(findCiJobsRow(0).text()).toContain('Not applicable');
          expect(findCiJobsRow(0).text()).not.toContain('Raw runner output');
        });
      });
    });

    describe('model', () => {
      describe('when modelName is provided', () => {
        beforeEach(() =>
          createComponent({
            props: {
              modelName: 'claude_sonnet_4_6',
              modelIdentifier: 'claude-sonnet-4-20250514',
            },
          }),
        );

        it('renders the model badge', () => {
          expect(findModelBadge().text()).toBe('claude_sonnet_4_6');
        });

        it('sets the model identifier as the tooltip', () => {
          expect(getBinding(findModelBadge().element, 'gl-tooltip').value).toBe(
            'claude-sonnet-4-20250514',
          );
        });
      });

      describe('when modelName is not provided', () => {
        beforeEach(() => createComponent({ props: { modelName: '' } }));

        it('does not render the model row', () => {
          expect(findRow('Default model').exists()).toBe(false);
          expect(findModelBadge().exists()).toBe(false);
        });
      });
    });
  });

  describe('session details enhancements', () => {
    const enhancedProvide = { glFeatures: { sessionDetailsEnhancements: true } };
    const enhancedProps = { agentName: 'Planner', modelName: 'claude_sonnet_4_6' };

    describe('when the flag is enabled', () => {
      beforeEach(() => createComponent({ props: enhancedProps, provide: enhancedProvide }));

      it('renders the agent row', () => {
        expect(findRowValue('Agent').text()).toBe('Planner');
      });

      it('labels the model row Model', () => {
        expect(findRow('Model').exists()).toBe(true);
        expect(findRow('Default model').exists()).toBe(false);
      });

      describe('when the session has no agent name', () => {
        beforeEach(() =>
          createComponent({
            props: { ...enhancedProps, agentName: '' },
            provide: enhancedProvide,
          }),
        );

        it('does not render the agent row', () => {
          expect(findRow('Agent').exists()).toBe(false);
        });
      });

      describe('when the agent is the flow that ran', () => {
        beforeEach(() =>
          createComponent({
            props: { ...enhancedProps, agentName: 'software_development' },
            provide: enhancedProvide,
          }),
        );

        it('does not render the agent row', () => {
          expect(findRow('Agent').exists()).toBe(false);
        });
      });
    });

    describe('when the flag is disabled', () => {
      beforeEach(() => createComponent({ props: enhancedProps }));

      it('does not render the agent row', () => {
        expect(findRow('Agent').exists()).toBe(false);
      });

      it('keeps the Default model label', () => {
        expect(findRow('Default model').exists()).toBe(true);
        expect(findRow('Model').exists()).toBe(false);
      });
    });
  });
});
