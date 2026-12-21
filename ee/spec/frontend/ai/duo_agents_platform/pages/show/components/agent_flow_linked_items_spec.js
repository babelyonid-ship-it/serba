import { GlAvatar, GlAvatarLink, GlBadge, GlIcon, GlLink, GlSprintf } from '@gitlab/ui';
import getAgentFlowLinkedItemsFixture from 'test_fixtures/graphql/ai/duo_agents_platform/get_agent_flow_linked_items.query.graphql.json';
import getAgentFlowLinkedItemsTriggeredNoteFixture from 'test_fixtures/graphql/ai/duo_agents_platform/get_agent_flow_linked_items_triggered_note.query.graphql.json';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { trimText } from 'helpers/text_helper';
import { createMockDirective } from 'helpers/vue_mock_directive';
import { RENDER_ALL_SLOTS_TEMPLATE, stubComponent } from 'helpers/stub_component';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import CiIcon from '~/vue_shared/components/ci_icon/ci_icon.vue';
import AgentStatusBadge from 'ee/ai/shared/widgets/agent_status_badge.vue';
import AgentFlowLinkedItems from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_linked_items.vue';
import AgentFlowLinkedItemsBadges from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_linked_items_badges.vue';
import AgentFlowLinkedItemsList from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_linked_items_list.vue';
import { AGENTS_PLATFORM_SHOW_ROUTE } from 'ee/ai/duo_agents_platform/router/constants';

import { mockWorkItem, mockMergeRequest, mockFlowTrigger } from 'ee_jest/ai/mocks';

const linkedItemsNode = getAgentFlowLinkedItemsFixture.data.duoWorkflowWorkflows.edges[0].node;
const fixtureWorkItemLinks = linkedItemsNode.workItemLinks.nodes;
const fixtureMergeRequestLinks = linkedItemsNode.mergeRequestLinks.nodes;
const fixtureNoteLinks = linkedItemsNode.noteLinks.nodes;
const fixturePipelineLinks = linkedItemsNode.pipelineLinks.nodes;
const fixtureWorkflowLinks = linkedItemsNode.workflowLinks.nodes;
const fixtureTriggeredNoteLinks =
  getAgentFlowLinkedItemsTriggeredNoteFixture.data.duoWorkflowWorkflows.edges[0].node.noteLinks
    .nodes;

const sourceWorkItem = fixtureWorkItemLinks.find(({ linkType }) => linkType === 'SOURCE').workItem;
const createdWorkItem = fixtureWorkItemLinks.find(
  ({ linkType }) => linkType === 'CREATED',
).workItem;
const createdMergeRequest = fixtureMergeRequestLinks[0].mergeRequest;
const createdNote = fixtureNoteLinks[0].note;
const triggeredNote = fixtureTriggeredNoteLinks[0].note;
const { pipeline } = fixturePipelineLinks[0];
const pipelineId = getIdFromGraphQLId(pipeline.id);
const { linkedWorkflow } = fixtureWorkflowLinks[0];
const linkedWorkflowId = getIdFromGraphQLId(linkedWorkflow.id);

describe('AgentFlowLinkedItems', () => {
  let wrapper;
  let mockRouter;

  beforeEach(() => {
    mockRouter = { push: jest.fn() };
  });

  const createComponent = ({ props = {}, provide = {} } = {}) => {
    wrapper = shallowMountExtended(AgentFlowLinkedItems, {
      propsData: {
        workItemLinks: fixtureWorkItemLinks,
        mergeRequestLinks: fixtureMergeRequestLinks,
        noteLinks: fixtureNoteLinks,
        pipelineLinks: fixturePipelineLinks,
        ...props,
      },
      provide: {
        isSidePanelView: true,
        ...provide,
      },
      directives: {
        GlResizeObserver: createMockDirective('gl-resize-observer'),
      },
      mocks: { $router: mockRouter },
      stubs: {
        AgentFlowLinkedItemsBadges,
        AgentFlowLinkedItemsList,
        CrudComponent: stubComponent(CrudComponent, { template: RENDER_ALL_SLOTS_TEMPLATE }),
        GlSprintf,
      },
    });
  };

  const findSection = () => wrapper.findByTestId('linked-items-section');
  const findCrudComponent = () => wrapper.findComponent(CrudComponent);
  const findHeading = () => wrapper.findByTestId('linked-items-heading');
  const findCount = () => wrapper.findByTestId('linked-items-count');
  const findSourceBadges = () =>
    wrapper.findByTestId('linked-items-source').findAllComponents(GlBadge);
  const findCreatedBadges = () =>
    wrapper.findByTestId('linked-items-created').findAllComponents(GlBadge);

  describe('when there are linked items', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders source work items and pipelines as badges', () => {
      const badges = findSourceBadges();

      expect(badges).toHaveLength(2);
      expect(badges.at(0).text()).toBe(`${sourceWorkItem.reference} ${sourceWorkItem.title}`);
      expect(badges.at(0).props('icon')).toBe('work-item-issue');
      expect(badges.at(0).attributes('href')).toBe(sourceWorkItem.webPath);
      expect(badges.at(1).text()).toBe(`#${pipelineId} ${pipeline.name}`);
      expect(badges.at(1).props('icon')).toBe('pipeline');
      expect(badges.at(1).attributes('href')).toBe(pipeline.path);
    });

    it('renders created work items, merge requests, and notes as badges', () => {
      const badges = findCreatedBadges();

      expect(badges).toHaveLength(3);
      expect(badges.at(0).text()).toBe(`${createdWorkItem.reference} ${createdWorkItem.title}`);
      expect(badges.at(0).props('icon')).toBe('work-item-task');
      expect(badges.at(1).text()).toBe(
        `${createdMergeRequest.reference} ${createdMergeRequest.title}`,
      );
      expect(badges.at(1).props('icon')).toBe('git-merge');
      expect(badges.at(1).attributes('href')).toBe(createdMergeRequest.webPath);
      expect(badges.at(2).text()).toBe(`Note on ${createdNote.discussion.noteable.reference}`);
      expect(badges.at(2).props('icon')).toBe('comment');
      expect(badges.at(2).attributes('href')).toBe(createdNote.url);
    });
  });

  describe('when in side panel view', () => {
    beforeEach(() => {
      createComponent({ provide: { isSidePanelView: true } });
    });

    it('renders the heading as an h4 with the total item count', () => {
      expect(findCrudComponent().exists()).toBe(false);
      expect(findHeading().element.tagName).toBe('H4');
      expect(findCount().text()).toBe('5 items');
    });
  });

  describe.each`
    triggerSource  | icon                | text
    ${'SCHEDULED'} | ${'clock'}          | ${'Schedule: Nightly dependency audit'}
    ${'SYSTEM'}    | ${'trigger-source'} | ${'Trigger: Nightly dependency audit'}
  `(
    'when the session was started by a $triggerSource flow trigger',
    ({ triggerSource, icon, text }) => {
      beforeEach(() => {
        createComponent({ props: { triggerSource, flowTrigger: mockFlowTrigger } });
      });

      it('renders the flow trigger linked to the automation before the other source items', () => {
        const badges = findSourceBadges();

        expect(findCount().text()).toBe('6 items');
        expect(badges).toHaveLength(3);
        expect(badges.at(0).text()).toBe(text);
        expect(badges.at(0).props('icon')).toBe(icon);
        expect(badges.at(0).attributes('href')).toBe(
          '/gitlab-org/test-project/-/automate/triggers/7',
        );
        expect(badges.at(1).text()).toBe(`${sourceWorkItem.reference} ${sourceWorkItem.title}`);
      });
    },
  );

  describe('when the trigger is deleted or not readable', () => {
    beforeEach(() => {
      createComponent({ props: { triggerSource: 'SCHEDULED', flowTrigger: null } });
    });

    it('does not render a flow trigger badge', () => {
      expect(findCount().text()).toBe('5 items');
      expect(findSourceBadges()).toHaveLength(2);
      expect(findSourceBadges().at(0).text()).toBe(
        `${sourceWorkItem.reference} ${sourceWorkItem.title}`,
      );
    });
  });

  describe('when the trigger has no namespace', () => {
    let badge;

    beforeEach(() => {
      createComponent({
        props: {
          flowTrigger: {
            ...mockFlowTrigger,
            description: 'Audit & fix',
            project: null,
            group: null,
          },
        },
      });
      badge = findSourceBadges().at(0);
    });

    it('renders the unescaped trigger name without a link', () => {
      expect(badge.text()).toBe('Trigger: Audit & fix');
      expect(badge.attributes('href')).toBeUndefined();
    });
  });

  it('links a group flow trigger to the group automation', () => {
    createComponent({
      props: {
        flowTrigger: {
          ...mockFlowTrigger,
          project: null,
          group: { id: 'gid://gitlab/Group/1', fullPath: 'gitlab-org' },
        },
      },
    });

    expect(findSourceBadges().at(0).attributes('href')).toBe(
      '/groups/gitlab-org/-/automate/triggers/7',
    );
  });

  describe('when the session was triggered from a comment', () => {
    beforeEach(() => {
      createComponent({
        props: {
          workItemLinks: [],
          mergeRequestLinks: [],
          noteLinks: fixtureTriggeredNoteLinks,
          pipelineLinks: [],
        },
      });
    });

    it('renders the triggering comment in the source row', () => {
      const badge = findSourceBadges().at(0);

      expect(findSourceBadges()).toHaveLength(1);
      expect(badge.text()).toBe(`Note on ${triggeredNote.discussion.noteable.reference}`);
      expect(badge.props('icon')).toBe('comment');
      expect(badge.attributes('href')).toBe(triggeredNote.url);
    });
  });

  describe('when the session was triggered from a pipeline', () => {
    beforeEach(() => {
      createComponent({
        props: {
          workItemLinks: [],
          mergeRequestLinks: [],
          noteLinks: [],
          pipelineLinks: fixturePipelineLinks,
        },
      });
    });

    it('renders the triggering pipeline in the source row', () => {
      const badge = findSourceBadges().at(0);

      expect(findSourceBadges()).toHaveLength(1);
      expect(badge.text()).toBe(`#${pipelineId} ${pipeline.name}`);
      expect(badge.props('icon')).toBe('pipeline');
      expect(badge.attributes('href')).toBe(pipeline.path);
    });
  });

  describe('when the session was restarted from another session', () => {
    const findSessionBadge = () => findSourceBadges().at(2);

    beforeEach(() => {
      createComponent({ props: { workflowLinks: fixtureWorkflowLinks } });
    });

    it('renders the source session after the other source items', () => {
      const badges = findSourceBadges();

      expect(badges).toHaveLength(3);
      expect(badges.at(0).text()).toBe(`${sourceWorkItem.reference} ${sourceWorkItem.title}`);
      expect(badges.at(1).text()).toBe(`#${pipelineId} ${pipeline.name}`);
      expect(findSessionBadge().text()).toBe(`${linkedWorkflow.title} #${linkedWorkflowId}`);
      expect(findSessionBadge().props('icon')).toBe('tanuki-ai');
      expect(findSessionBadge().attributes('href')).toBe(linkedWorkflow.webPath);
    });

    it('opens the source session with the router on a plain click', async () => {
      const event = { metaKey: false, ctrlKey: false, shiftKey: false, preventDefault: jest.fn() };
      await findSessionBadge().vm.$emit('click', event);

      expect(event.preventDefault).toHaveBeenCalledTimes(1);
      expect(mockRouter.push).toHaveBeenCalledWith({
        name: AGENTS_PLATFORM_SHOW_ROUTE,
        params: { id: linkedWorkflowId },
      });
    });

    describe.each(['metaKey', 'ctrlKey', 'shiftKey', 'altKey'])(
      'when %s is pressed',
      (modifier) => {
        let event;

        beforeEach(async () => {
          event = {
            metaKey: false,
            ctrlKey: false,
            shiftKey: false,
            [modifier]: true,
            preventDefault: jest.fn(),
          };
          await findSessionBadge().vm.$emit('click', event);
        });

        it('leaves the default alone, so the browser handles the click', () => {
          expect(event.preventDefault).not.toHaveBeenCalled();
        });

        it('does not navigate with the router', () => {
          expect(mockRouter.push).not.toHaveBeenCalled();
        });
      },
    );

    describe('when another source item is clicked', () => {
      let event;

      beforeEach(async () => {
        event = { metaKey: false, ctrlKey: false, shiftKey: false, preventDefault: jest.fn() };
        await findSourceBadges().at(0).vm.$emit('click', event);
      });

      it('follows the href', () => {
        expect(event.preventDefault).not.toHaveBeenCalled();
        expect(mockRouter.push).not.toHaveBeenCalled();
      });
    });
  });

  describe('when the source session is not readable', () => {
    beforeEach(() => {
      createComponent({
        props: {
          workItemLinks: [],
          mergeRequestLinks: [],
          noteLinks: [],
          pipelineLinks: [],
          workflowLinks: [{ ...fixtureWorkflowLinks[0], linkedWorkflow: null }],
        },
      });
    });

    it('does not render the linked items section', () => {
      expect(findSection().exists()).toBe(false);
    });
  });

  describe('when a pipeline is linked as created', () => {
    beforeEach(() => {
      createComponent({
        props: {
          workItemLinks: [],
          mergeRequestLinks: [],
          noteLinks: [],
          pipelineLinks: [{ ...fixturePipelineLinks[0], linkType: 'CREATED' }],
        },
      });
    });

    it('renders the pipeline in the created row', () => {
      expect(findCreatedBadges()).toHaveLength(1);
      expect(findCreatedBadges().at(0).text()).toBe(`#${pipelineId} ${pipeline.name}`);
    });
  });

  describe('when the triggering pipeline has no name', () => {
    beforeEach(() => {
      createComponent({
        props: {
          workItemLinks: [],
          mergeRequestLinks: [],
          noteLinks: [],
          pipelineLinks: [{ ...fixturePipelineLinks[0], pipeline: { ...pipeline, name: null } }],
        },
      });
    });

    it('falls back to the pipeline reference alone', () => {
      expect(findSourceBadges().at(0).text()).toBe(`#${pipelineId}`);
    });
  });

  describe('in full page view', () => {
    const findItems = (rowId) => wrapper.findByTestId(rowId).findAll('[data-testid="linked-item"]');

    beforeEach(() => {
      createComponent({ provide: { isSidePanelView: false } });
    });

    it('renders a collapsible card titled Linked items, like the work item widget', () => {
      expect(findCrudComponent().props()).toMatchObject({
        title: 'Linked items',
        isCollapsible: true,
      });
    });

    it('renders the total item count as a badge', () => {
      expect(findCrudComponent().find('[data-testid="slot-count"]').text()).toBe('5');
      expect(findCount().attributes('aria-label')).toBe('5 items');
    });

    it('lists the items under a heading per row, like the work item linked items', () => {
      expect(wrapper.findByTestId('linked-items-source').find('h3').text()).toBe('Source');
      expect(wrapper.findByTestId('linked-items-created').find('h3').text()).toBe('Created');
      expect(findSourceBadges()).toHaveLength(0);
    });

    it('renders each item with its icon, title link, and reference', () => {
      const item = findItems('linked-items-created').at(1);

      expect(item.findComponent(GlIcon).props()).toMatchObject({
        name: 'git-merge',
        variant: 'current',
      });
      expect(item.findComponent(GlLink).text()).toBe(createdMergeRequest.title);
      expect(item.findComponent(GlLink).attributes('href')).toBe(createdMergeRequest.webPath);
      expect(item.findComponent(GlLink).classes()).toEqual(
        expect.arrayContaining(['gl-text-default', 'gl-leading-20']),
      );
      expect(item.text()).toContain(createdMergeRequest.reference);
    });

    it('renders items without a separate title by their label', () => {
      expect(findItems('linked-items-created').at(2).findComponent(GlLink).text()).toBe(
        `Note on ${createdNote.discussion.noteable.reference}`,
      );
    });

    it('shows every item without a show-more button', () => {
      expect(findItems('linked-items-created')).toHaveLength(3);
      expect(wrapper.findByTestId('linked-items-created-toggle').exists()).toBe(false);
    });

    const findStatus = (row, index) =>
      findItems(row).at(index).find('[data-testid="linked-item-status"]');

    it('renders no status badge for open work items and merge requests', () => {
      expect(findStatus('linked-items-source', 0).exists()).toBe(false);
      expect(findStatus('linked-items-created', 1).exists()).toBe(false);
    });

    describe.each`
      name               | links                  | linkKey           | state       | text        | variant
      ${'work item'}     | ${'workItemLinks'}     | ${'workItem'}     | ${'CLOSED'} | ${'Closed'} | ${'info'}
      ${'merge request'} | ${'mergeRequestLinks'} | ${'mergeRequest'} | ${'closed'} | ${'Closed'} | ${'danger'}
      ${'merge request'} | ${'mergeRequestLinks'} | ${'mergeRequest'} | ${'merged'} | ${'Merged'} | ${'info'}
    `('with a $state $name', ({ links, linkKey, state, text, variant }) => {
      beforeEach(() => {
        const link = { linkType: 'CREATED', [linkKey]: { ...createdMergeRequest, state } };

        createComponent({
          props: {
            workItemLinks: [],
            mergeRequestLinks: [],
            noteLinks: [],
            pipelineLinks: [],
            [links]: [link],
          },
          provide: { isSidePanelView: false },
        });
      });

      it(`renders a ${text} badge without an icon`, () => {
        const badge = findStatus('linked-items-created', 0);

        expect(badge.text()).toBe(text);
        expect(badge.props()).toMatchObject({ variant, icon: null });
      });
    });

    it('renders the pipeline status with the CI icon', () => {
      expect(findItems('linked-items-source').at(1).findComponent(CiIcon).props()).toMatchObject({
        status: pipeline.detailedStatus,
        showStatusText: true,
        useLink: false,
      });
    });

    it.each`
      row                       | index | name               | getAuthor                           | message
      ${'linked-items-source'}  | ${0}  | ${'work item'}     | ${() => sourceWorkItem.author}      | ${'Created by'}
      ${'linked-items-source'}  | ${1}  | ${'pipeline'}      | ${() => pipeline.user}              | ${'Triggered by'}
      ${'linked-items-created'} | ${1}  | ${'merge request'} | ${() => createdMergeRequest.author} | ${'Created by'}
      ${'linked-items-created'} | ${2}  | ${'note'}          | ${() => createdNote.author}         | ${'Created by'}
    `('renders the $name author with their avatar', ({ row, index, getAuthor, message }) => {
      const author = getAuthor();
      const item = findItems(row).at(index);

      expect(trimText(item.find('[data-testid="linked-item-author"]').text())).toBe(
        `${message} ${author.name}`,
      );
      expect(item.findComponent(GlAvatarLink).attributes()).toMatchObject({
        href: author.webPath,
        'data-user-id': String(getIdFromGraphQLId(author.id)),
      });
      expect(item.findComponent(GlAvatar).props('src')).toBe(author.avatarUrl);
      expect(item.findComponent(GlAvatar).attributes('alt')).toBe('');
      expect(item.findComponent(GlAvatarLink).classes()).not.toContain('gl-font-bold');
    });

    it('renders notes without a status', () => {
      expect(
        findItems('linked-items-created').at(2).find('[data-testid="linked-item-status"]').exists(),
      ).toBe(false);
    });

    describe('when the session was restarted from another session', () => {
      beforeEach(() => {
        createComponent({
          props: { workflowLinks: fixtureWorkflowLinks },
          provide: { isSidePanelView: false },
        });
      });

      it('renders the formatted source session status with the agent status badge', () => {
        expect(linkedWorkflow.humanStatus).toBe('created');
        expect(
          findItems('linked-items-source').at(2).findComponent(AgentStatusBadge).props(),
        ).toMatchObject({ status: linkedWorkflow.status, humanStatus: 'Created' });
      });

      it('renders the user who triggered the source session', () => {
        expect(
          trimText(
            findItems('linked-items-source')
              .at(2)
              .find('[data-testid="linked-item-author"]')
              .text(),
          ),
        ).toBe(`Triggered by ${linkedWorkflow.user.name}`);
      });
    });
  });

  describe('when a note has no resolvable noteable', () => {
    beforeEach(() => {
      createComponent({
        props: {
          workItemLinks: [],
          mergeRequestLinks: [],
          pipelineLinks: [],
          noteLinks: [
            {
              linkType: 'CREATED',
              note: {
                id: 'gid://gitlab/Note/60',
                url: 'https://gitlab.com/gitlab-org/test-project/-/snippets/1#note_60',
                discussion: null,
              },
            },
          ],
        },
      });
    });

    it('falls back to a generic note label', () => {
      expect(findCreatedBadges().at(0).text()).toBe('Note');
    });
  });

  describe('when there are no linked items', () => {
    beforeEach(() => {
      createComponent({
        props: { workItemLinks: [], mergeRequestLinks: [], noteLinks: [], pipelineLinks: [] },
      });
    });

    it('does not render the section', () => {
      expect(findSection().exists()).toBe(false);
    });
  });

  describe('when there are no source links but legacy associations exist', () => {
    beforeEach(() => {
      createComponent({
        props: {
          workItemLinks: [],
          mergeRequestLinks: fixtureMergeRequestLinks,
          noteLinks: [],
          pipelineLinks: [],
          workItem: mockWorkItem,
          mergeRequest: mockMergeRequest,
        },
      });
    });

    it('falls back to the legacy work item and merge request for the source row', () => {
      const badges = findSourceBadges();

      expect(badges).toHaveLength(2);
      expect(badges.at(0).text()).toBe('#42 Legacy work item');
      expect(badges.at(0).attributes('href')).toBe('/gitlab-org/test-project/-/work_items/42');
      expect(badges.at(1).text()).toBe('!7 Legacy merge request');
      expect(badges.at(1).attributes('href')).toBe('/gitlab-org/test-project/-/merge_requests/7');
    });
  });

  describe('when source links and legacy associations both exist', () => {
    beforeEach(() => {
      createComponent({
        props: {
          pipelineLinks: [],
          workItem: mockWorkItem,
          mergeRequest: mockMergeRequest,
        },
      });
    });

    it('does not duplicate the source row with legacy items', () => {
      expect(findSourceBadges()).toHaveLength(1);
      expect(findSourceBadges().at(0).text()).toBe(
        `${sourceWorkItem.reference} ${sourceWorkItem.title}`,
      );
    });
  });

  describe('when a row has no items', () => {
    beforeEach(() => {
      createComponent({
        props: {
          workItemLinks: [],
          mergeRequestLinks: fixtureMergeRequestLinks,
          noteLinks: [],
          pipelineLinks: [],
        },
      });
    });

    it('does not render the empty row', () => {
      expect(wrapper.findByTestId('linked-items-source').exists()).toBe(false);
      expect(findCount().text()).toBe('1 item');
    });
  });
});
