import { GlAvatar, GlCard, GlIcon, GlTruncate } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SessionDetailsCards from 'ee/agent_artifacts/components/session_details_cards.vue';
import ClientTypeIcon from 'ee/agent_artifacts/components/client_type_icon.vue';
import SessionActionsTimeline from 'ee/agent_artifacts/components/session_actions_timeline.vue';
import SessionLinkedItems from 'ee/agent_artifacts/components/session_linked_items.vue';
import ViolationsBadge from 'ee/agent_artifacts/components/violations_badge.vue';
import { EM_DASH, usageEmptyTooltip } from 'ee/agent_artifacts/utils';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import { mockGroupedSessionLinks, mockUser } from '../mock_data';

jest.mock('ee/ai/duo_agents_platform/utils', () => ({
  formatAgentDefinition: jest.fn(() => 'False positive detection'),
}));

describe('SessionDetailsCards', () => {
  let wrapper;

  const mockActiveItem = {
    id: 'gid://gitlab/Ai::Governance::Session/502',
    sessionId: 'abc-123',
    source: 'CLAUDE_CODE_GLAB',
    agentType: 'claude-code',
    flowType: null,
    sessionStartedAt: '2024-01-01T12:00:00Z',
    webPath: '/gitlab-org/security-scanner/-/automate/agent-sessions/502',
    downloadPath: null,
    project: {
      name: 'security-scanner',
      webPath: '/gitlab-org/security-scanner',
    },
    triggeredBy: mockUser,
  };

  const createComponent = (props = {}, { stubs = {}, glFeatures = {} } = {}) => {
    wrapper = shallowMountExtended(SessionDetailsCards, {
      propsData: {
        activeItem: mockActiveItem,
        sessionId: mockActiveItem.id,
        ...props,
      },
      provide: { glFeatures },
      stubs: { GlCard, ...stubs },
    });
  };

  const findCardTitles = () =>
    wrapper.findAllComponents(GlCard).wrappers.map((card) => card.find('h3').text());
  const findDetail = (type) => wrapper.findByTestId(`session-detail-${type}`);
  const findDetailLabels = () =>
    wrapper
      .findAll('dt')
      .wrappers.map((label) => [label.text(), label.findComponent(GlIcon).props('name')]);
  const findLinkedItems = () => wrapper.findComponent(SessionLinkedItems);
  const findTimeline = () => wrapper.findComponent(SessionActionsTimeline);

  describe('cards', () => {
    it('renders the Details, Linked items and Actions cards in order', () => {
      createComponent({ links: mockGroupedSessionLinks });

      expect(findCardTitles()).toEqual(['Details', 'Linked items', 'Actions']);
    });

    describe.each([
      ['null', null],
      ['empty', { startedFrom: [], created: [], hasMore: false }],
    ])('when the links are %s', (_, links) => {
      beforeEach(() => {
        createComponent({ links });
      });

      it('leaves out the Linked items card', () => {
        expect(findCardTitles()).toEqual(['Details', 'Actions']);
        expect(findLinkedItems().exists()).toBe(false);
      });
    });

    describe('when there is no session id', () => {
      it('leaves out the Actions card', () => {
        createComponent({ sessionId: null });

        expect(findCardTitles()).toEqual(['Details']);
      });
    });
  });

  describe('Details card', () => {
    beforeEach(() => {
      createComponent();
    });

    it('lists the details in order, each with its icon', () => {
      expect(findDetailLabels()).toEqual([
        ['Agent', 'agent-ai'],
        ['Date', 'clock'],
        ['Client type', 'connected'],
        ['Trigger event', 'bolt'],
        ['User', 'user'],
        ['Project', 'project'],
      ]);
    });

    it('stacks the details in one column and uses three on wider containers', () => {
      expect(wrapper.find('dl').classes()).toEqual(
        expect.arrayContaining(['gl-grid-cols-1', '@sm:gl-grid-cols-3']),
      );
    });

    it('names the agent with its logo', () => {
      expect(wrapper.findByTestId('agent-name').text()).toBe('Claude');
      expect(findDetail('agent').findComponent(ClientTypeIcon).props('logo')).toBe(
        'file-mock-claude.svg',
      );
      expect(wrapper.findByTestId('agent-flow').exists()).toBe(false);
    });

    it('shows the start date', () => {
      expect(wrapper.findByTestId('formatted-date').text()).toBe('2024-01-01 12:00:00 UTC');
    });

    it('shows how the session reached GitLab as the client type', () => {
      expect(wrapper.findByTestId('client-type').text()).toBe('Claude (glab)');
    });

    describe('trigger event', () => {
      it.each`
        triggerEventType                 | label
        ${'MENTION'}                     | ${'Mention'}
        ${'ASSIGN'}                      | ${'Assign'}
        ${'ASSIGN_REVIEWER'}             | ${'Assign reviewer'}
        ${'PIPELINE_HOOKS'}              | ${'Pipeline events'}
        ${'MERGE_REQUEST'}               | ${'Merge request'}
        ${'MERGE_REQUEST_READY'}         | ${'Merge request marked ready'}
        ${'MERGE_REQUEST_CODE_CONFLICT'} | ${'Merge request conflict'}
        ${'WORK_ITEM'}                   | ${'Work item'}
        ${'COMMIT_TO_DEFAULT_BRANCH'}    | ${'Commit to default branch'}
        ${'SCHEDULED'}                   | ${'Schedule'}
        ${'SECURITY_POLICY'}             | ${'Security policy'}
        ${'MERGE_REQUEST_HOOKS'}         | ${'Merge request events'}
        ${'ISSUE_HOOKS'}                 | ${'Issue events'}
        ${'NOTE_HOOKS'}                  | ${'Comment events'}
        ${'WIKI_PAGE_HOOKS'}             | ${'Wiki page events'}
      `('shows $label for $triggerEventType', ({ triggerEventType, label }) => {
        createComponent({ activeItem: { ...mockActiveItem, triggerEventType } });

        expect(wrapper.findByTestId('trigger-event').text()).toBe(label);
        expect(wrapper.findByTestId('trigger-event-empty').exists()).toBe(false);
      });

      it.each([null, undefined, 'NONE', 'UNKNOWN'])('shows a dash for %s', (triggerEventType) => {
        createComponent({ activeItem: { ...mockActiveItem, triggerEventType } });

        expect(wrapper.findByTestId('trigger-event').exists()).toBe(false);
        expect(wrapper.findByTestId('trigger-event-empty').text()).toBe(EM_DASH);
      });
    });

    it('shows the user with their avatar and a link', () => {
      expect(findDetail('user').findComponent(GlAvatar).props('src')).toBe(mockUser.avatarUrl);
      expect(wrapper.findByTestId('user-link').attributes('href')).toBe(mockUser.webPath);
      expect(findDetail('user').findComponent(GlTruncate).props('text')).toBe(mockUser.name);
    });

    it('shows the project with its avatar and a link', () => {
      expect(findDetail('project').findComponent(GlAvatar).props('entityName')).toBe(
        'security-scanner',
      );
      expect(wrapper.findByTestId('project-link').attributes('href')).toBe(
        '/gitlab-org/security-scanner',
      );
      expect(findDetail('project').findComponent(GlTruncate).props('text')).toBe(
        'security-scanner',
      );
    });
  });

  describe('for a GitLab Duo flow', () => {
    beforeEach(() => {
      createComponent({
        activeItem: {
          ...mockActiveItem,
          source: 'GITLAB_DUO',
          agentType: null,
          flowType: 'false_positive_detection/v1',
        },
      });
    });

    it('names the agent and the flow that ran', () => {
      expect(wrapper.findByTestId('agent-name').text()).toBe('GitLab Duo');
      expect(findDetail('agent').findComponent(ClientTypeIcon).props('clientType').icon).toBe(
        'tanuki-ai',
      );
      expect(wrapper.findByTestId('agent-flow').text()).toBe('False positive detection');
    });

    it('shows GitLab Duo as the client type', () => {
      expect(wrapper.findByTestId('client-type').text()).toBe('GitLab Duo');
    });
  });

  describe('with missing details', () => {
    beforeEach(() => {
      createComponent({
        activeItem: { ...mockActiveItem, source: null, triggeredBy: null, project: null },
      });
    });

    it.each(['client-type', 'user-empty', 'project-empty'])('shows a dash for %s', (testId) => {
      expect(wrapper.findByTestId(testId).text()).toBe(EM_DASH);
    });

    it('does not render the user or project links', () => {
      expect(wrapper.findByTestId('user-link').exists()).toBe(false);
      expect(wrapper.findByTestId('project-link').exists()).toBe(false);
    });
  });

  describe('Linked items card', () => {
    it('passes the links to the linked items', () => {
      createComponent({ links: { ...mockGroupedSessionLinks, hasMore: true } });

      expect(findLinkedItems().props()).toEqual({
        startedFrom: mockGroupedSessionLinks.startedFrom,
        created: mockGroupedSessionLinks.created,
        hasMore: true,
        sessionPath: mockActiveItem.webPath,
        frameless: true,
      });
    });

    it('renders the linked items inside its card, without their own frame', () => {
      createComponent(
        { links: mockGroupedSessionLinks },
        { stubs: { SessionLinkedItems, CrudComponent } },
      );

      expect(wrapper.findComponent(CrudComponent).exists()).toBe(false);
      expect(
        wrapper
          .find('[data-testid="session-linked-items-card"] [data-testid="linked-items-source"]')
          .exists(),
      ).toBe(true);
    });

    describe('when only more links exist', () => {
      it('renders', () => {
        createComponent({ links: { startedFrom: [], created: [], hasMore: true } });

        expect(findLinkedItems().exists()).toBe(true);
      });
    });
  });

  describe('Actions card', () => {
    const events = [{ id: 'event-1' }];
    const pageInfo = { hasNextPage: true };

    beforeEach(() => {
      createComponent({
        events,
        pageInfo,
        isLoading: true,
        hasError: true,
        flowName: 'Claude (glab)',
      });
    });

    it('passes the events and their state to the timeline', () => {
      expect(findTimeline().props()).toEqual({
        activeItem: mockActiveItem,
        events,
        pageInfo,
        isLoading: true,
        hasError: true,
        flowName: 'Claude (glab)',
      });
    });

    it.each(['next', 'prev'])('re-emits %s from the timeline', (direction) => {
      findTimeline().vm.$emit(direction, 'cursor-1');

      expect(wrapper.emitted(direction)).toEqual([['cursor-1']]);
    });
  });
  describe('usage details', () => {
    const usageFeatures = { aiGovernanceSessionUsage: true };
    const availableUsage = {
      status: 'AVAILABLE',
      unavailableReason: null,
      credits: 12.5,
      primaryModel: 'claude-sonnet-4',
    };
    const createUsageComponent = (usage, glFeatures = usageFeatures) =>
      createComponent(
        { activeItem: { ...mockActiveItem, source: 'GITLAB_DUO', usage } },
        { glFeatures },
      );

    describe('when billing reported them', () => {
      it('shows the credits and the model', () => {
        createUsageComponent(availableUsage);

        expect(findDetail('usage').find('dt').text()).toBe('Usage');
        expect(wrapper.findByTestId('usage').text()).toBe('12.5 credits');
        expect(wrapper.findByTestId('model').text()).toBe('claude-sonnet-4');
      });
    });

    describe('when billing reported no model', () => {
      it('leaves out the model', () => {
        createUsageComponent({ ...availableUsage, primaryModel: null });

        expect(findDetail('usage').exists()).toBe(true);
        expect(findDetail('model').exists()).toBe(false);
      });
    });

    describe('when usage is pending', () => {
      it('shows an em dash with the reason', () => {
        createUsageComponent({ status: 'PENDING' });

        const empty = wrapper.findByTestId('usage-empty');

        expect(empty.text()).toBe(EM_DASH);
        expect(empty.attributes('title')).toBe(usageEmptyTooltip(wrapper.props('activeItem')));
        expect(empty.attributes('title')).not.toBe('');
        expect(findDetail('model').exists()).toBe(false);
      });
    });

    describe('when the aiGovernanceSessionUsage flag is off', () => {
      it('has no usage details', () => {
        createUsageComponent(availableUsage, {});

        expect(findDetail('usage').exists()).toBe(false);
        expect(findDetail('model').exists()).toBe(false);
      });
    });
  });

  describe('violations badge', () => {
    it("shows the session's violations count", () => {
      createComponent({ activeItem: { ...mockActiveItem, violationsCount: 3 } });

      expect(wrapper.findComponent(ViolationsBadge).props('count')).toBe(3);
    });

    describe('when the session has none', () => {
      it('passes no count', () => {
        createComponent();

        expect(wrapper.findComponent(ViolationsBadge).props('count')).toBe(null);
      });
    });
  });
});
