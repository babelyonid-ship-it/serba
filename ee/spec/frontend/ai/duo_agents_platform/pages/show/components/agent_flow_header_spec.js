import { GlLink, GlSkeletonLoader, GlSprintf, GlTruncate } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import AgentFlowHeader from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_header.vue';
import AgentStatusBadge from 'ee/ai/shared/widgets/agent_status_badge.vue';
import AgentFlowTriggeredUser from 'ee/ai/duo_agents_platform/components/common/agent_flow_triggered_user.vue';
import AgentSessionActions from 'ee/ai/duo_agents_platform/pages/show/components/agent_session_actions.vue';
import { AGENTS_PLATFORM_SHOW_ROUTE } from 'ee/ai/duo_agents_platform/router/constants';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import { capitalizeFirstCharacter } from '~/lib/utils/text_utility';
import { mockRestartedAs, mockUser1 } from 'ee_jest/ai/mocks';

jest.mock('~/lib/utils/datetime/timeago_utility');

const VALID_DATE = '2024-01-15T10:00:00.000Z';

describe('AgentFlowHeader', () => {
  let wrapper;

  const mockRouter = { push: jest.fn() };

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(AgentFlowHeader, {
      propsData: {
        isLoading: false,
        humanStatus: props.status && capitalizeFirstCharacter(props.status.toLowerCase()),
        ...props,
      },
      mocks: { $router: mockRouter },
      stubs: { GlSprintf },
    });
  };

  const findSkeletonLoader = () => wrapper.findComponent(GlSkeletonLoader);
  const findPageHeader = () => wrapper.find('header');
  const findStatusBadge = () => wrapper.findComponent(AgentStatusBadge);
  const findLastUpdated = () => wrapper.findByTestId('agent-flow-last-updated');
  const findStartedAt = () => wrapper.findByTestId('agent-flow-started-at');
  const findSeparator = () => wrapper.findByTestId('timestamp-separator');
  const findStatusSeparator = () => wrapper.findByTestId('status-separator');
  const findSessionActions = () => wrapper.findComponent(AgentSessionActions);
  const findProjectName = () => wrapper.findByTestId('agent-flow-project-name');
  const findProjectLabel = () => findProjectName().findComponent(GlTruncate);
  const findProjectSeparator = () => wrapper.findByTestId('project-separator');
  const findTriggeredUser = () => wrapper.findComponent(AgentFlowTriggeredUser);
  const findLatestRetry = () => wrapper.findByTestId('agent-flow-latest-retry');
  const findLatestRetryLink = () => findLatestRetry().findComponent(GlLink);

  describe('when loading', () => {
    beforeEach(() => createComponent({ isLoading: true, isSidePanelView: true }));

    it('renders the skeleton loader', () => {
      expect(findSkeletonLoader().exists()).toBe(true);
    });

    it('does not render the page header', () => {
      expect(findPageHeader().exists()).toBe(false);
    });
  });

  describe('when not loading', () => {
    beforeEach(() => createComponent({ isSidePanelView: true }));

    it('renders the page header', () => {
      expect(findPageHeader().exists()).toBe(true);
    });

    it('does not render the skeleton loader', () => {
      expect(findSkeletonLoader().exists()).toBe(false);
    });
  });

  describe.each`
    isSidePanelView
    ${false}
    ${true}
  `('status badge follow-up with isSidePanelView $isSidePanelView', ({ isSidePanelView }) => {
    it('tells the badge the user can follow up with canSendMessage', () => {
      createComponent({ status: 'IDLE', isSidePanelView, canSendMessage: true });

      expect(findStatusBadge().props('canFollowUp')).toBe(true);
    });

    it('tells the badge the user cannot follow up by default', () => {
      createComponent({ status: 'IDLE', isSidePanelView });

      expect(findStatusBadge().props('canFollowUp')).toBe(false);
    });
  });

  describe('when isSidePanelView is false', () => {
    it('does not render the session actions', () => {
      createComponent({ status: 'RUNNING', canUpdateWorkflow: true });

      expect(findSessionActions().exists()).toBe(false);
    });

    describe('status badge', () => {
      describe('when status is provided', () => {
        beforeEach(() => createComponent({ status: 'RUNNING', humanStatus: 'Running' }));

        it('renders with correct props', () => {
          expect(findStatusBadge().props()).toMatchObject({
            status: 'RUNNING',
            humanStatus: 'Running',
          });
        });
      });

      describe('when no status is provided', () => {
        beforeEach(() => createComponent());

        it('does not render', () => {
          expect(findStatusBadge().exists()).toBe(false);
        });
      });
    });

    describe('read-only label', () => {
      const findReadOnlyIcon = () => wrapper.findComponentByTestId('agent-flow-read-only-icon');
      const findReadOnlyLabel = () => wrapper.findByTestId('agent-flow-read-only-label');

      describe.each`
        sourceType               | status                           | icon          | label
        ${'DUO_CLI_INTERACTIVE'} | ${'INPUT_REQUIRED'}              | ${'terminal'} | ${'CLI'}
        ${'DUO_CLI_ACP'}         | ${'TOOL_CALL_APPROVAL_REQUIRED'} | ${'terminal'} | ${'CLI'}
        ${'IDE_EXTENSION'}       | ${'INPUT_REQUIRED'}              | ${'code'}     | ${'IDE'}
        ${'IDE_EXTENSION'}       | ${'PLAN_APPROVAL_REQUIRED'}      | ${'code'}     | ${'IDE'}
      `('when the session is $sourceType in $status', ({ sourceType, status, icon, label }) => {
        beforeEach(() => createComponent({ status, sourceType }));

        it(`renders the ${icon} icon and ${label} label`, () => {
          expect(findReadOnlyIcon().props('name')).toBe(icon);
          expect(findReadOnlyLabel().text()).toBe(label);
        });

        it('does not render the status badge', () => {
          expect(findStatusBadge().exists()).toBe(false);
        });
      });

      describe.each`
        sourceType               | status
        ${'DUO_CLI_INTERACTIVE'} | ${'RUNNING'}
        ${'DUO_CLI_INTERACTIVE'} | ${'FAILED'}
        ${'DUO_CLI_INTERACTIVE'} | ${'FINISHED'}
        ${'DUO_CLI_INTERACTIVE'} | ${'STOPPED'}
        ${'DUO_CLI_RUN'}         | ${'INPUT_REQUIRED'}
      `('when the session is $sourceType in $status', ({ sourceType, status }) => {
        beforeEach(() => createComponent({ status, sourceType }));

        it('renders the status badge instead of the read-only label', () => {
          expect(findReadOnlyLabel().exists()).toBe(false);
          expect(findStatusBadge().exists()).toBe(true);
        });
      });
    });

    describe('started at', () => {
      describe('when createdAt is a valid date', () => {
        beforeEach(() =>
          createComponent({
            createdAt: VALID_DATE,
            user: mockUser1,
          }),
        );

        it('renders', () => {
          expect(findStartedAt().exists()).toBe(true);
        });

        it('renders a TimeAgoTooltip with the createdAt value', () => {
          expect(findStartedAt().findComponent(TimeAgoTooltip).props('time')).toBe(VALID_DATE);
        });

        it('renders the triggered user by full name in bold, with compact off', () => {
          expect(findStartedAt().findComponent(AgentFlowTriggeredUser).props()).toMatchObject({
            user: mockUser1,
            compact: false,
            fullName: true,
            bold: true,
          });
        });

        it('nudges the triggered user avatar to line up with the sentence text', () => {
          expect(findStartedAt().findComponent(AgentFlowTriggeredUser).props('avatarClass')).toBe(
            'gl-mt-1',
          );
        });
      });

      describe.each(['', 'not-a-date'])('when createdAt is "%s"', (createdAt) => {
        beforeEach(() => createComponent({ createdAt }));

        it('does not render', () => {
          expect(findStartedAt().exists()).toBe(false);
        });
      });
    });

    describe('last updated', () => {
      describe.each(['FINISHED', 'FAILED', 'STOPPED'])('when status is %s', (status) => {
        beforeEach(() => createComponent({ status, updatedAt: VALID_DATE }));

        it('renders', () => {
          expect(findLastUpdated().exists()).toBe(true);
        });

        it('renders a TimeAgoTooltip with the updatedAt value', () => {
          expect(findLastUpdated().findComponent(TimeAgoTooltip).props('time')).toBe(VALID_DATE);
        });
      });

      describe('when status is non-terminal', () => {
        beforeEach(() => createComponent({ status: 'RUNNING', updatedAt: VALID_DATE }));

        it('does not render', () => {
          expect(findLastUpdated().exists()).toBe(false);
        });
      });

      describe.each(['', 'not-a-date'])('when updatedAt is "%s"', (updatedAt) => {
        beforeEach(() => createComponent({ status: 'FINISHED', updatedAt }));

        it('does not render even for a terminal status', () => {
          expect(findLastUpdated().exists()).toBe(false);
        });
      });
    });

    describe('separator dot', () => {
      describe('when status is terminal, updatedAt and createdAt are valid', () => {
        beforeEach(() =>
          createComponent({ status: 'FINISHED', updatedAt: VALID_DATE, createdAt: VALID_DATE }),
        );

        it('renders', () => {
          expect(findSeparator().exists()).toBe(true);
        });
      });

      describe('when createdAt is absent', () => {
        beforeEach(() => createComponent({ status: 'FINISHED', updatedAt: VALID_DATE }));

        it('does not render', () => {
          expect(findSeparator().exists()).toBe(false);
        });
      });

      describe('when updatedAt is absent', () => {
        beforeEach(() => createComponent({ status: 'FINISHED', createdAt: VALID_DATE }));

        it('does not render', () => {
          expect(findSeparator().exists()).toBe(false);
        });
      });

      describe('when status is non-terminal', () => {
        beforeEach(() =>
          createComponent({ status: 'RUNNING', updatedAt: VALID_DATE, createdAt: VALID_DATE }),
        );

        it('does not render', () => {
          expect(findSeparator().exists()).toBe(false);
        });
      });
    });

    describe('status separator dot', () => {
      describe('with a status and a timestamp', () => {
        beforeEach(() => createComponent({ status: 'RUNNING', createdAt: VALID_DATE }));

        it('renders between the badge and the timestamp', () => {
          expect(
            findStatusBadge().element.compareDocumentPosition(findStatusSeparator().element),
          ).toBe(Node.DOCUMENT_POSITION_FOLLOWING);
          expect(
            findStatusSeparator().element.compareDocumentPosition(findStartedAt().element),
          ).toBe(Node.DOCUMENT_POSITION_FOLLOWING);
        });
      });

      describe('with a read-only label and a timestamp', () => {
        beforeEach(() =>
          createComponent({
            status: 'INPUT_REQUIRED',
            sourceType: 'DUO_CLI_INTERACTIVE',
            createdAt: VALID_DATE,
          }),
        );

        it('renders', () => {
          expect(findStatusSeparator().exists()).toBe(true);
        });
      });

      describe('without a status', () => {
        beforeEach(() => createComponent({ createdAt: VALID_DATE }));

        it('does not render', () => {
          expect(findStatusSeparator().exists()).toBe(false);
        });
      });

      describe('without a timestamp', () => {
        beforeEach(() => createComponent({ status: 'RUNNING' }));

        it('does not render', () => {
          expect(findStatusSeparator().exists()).toBe(false);
        });
      });
    });
  });

  describe('when isSidePanelView is true', () => {
    beforeEach(() => createComponent({ isSidePanelView: true }));

    it('renders the page header', () => {
      expect(findPageHeader().exists()).toBe(true);
    });

    describe('status badge', () => {
      describe('when status is provided', () => {
        beforeEach(() =>
          createComponent({ isSidePanelView: true, status: 'RUNNING', humanStatus: 'Running' }),
        );

        it('renders with correct props', () => {
          expect(findStatusBadge().props()).toMatchObject({
            status: 'RUNNING',
            humanStatus: 'Running',
          });
        });
      });

      describe('when no status is provided', () => {
        it('does not render', () => {
          expect(findStatusBadge().exists()).toBe(false);
        });
      });
    });

    describe('read-only label', () => {
      const findReadOnlyLabel = () => wrapper.findByTestId('agent-flow-read-only-label');

      describe('when the session is an idle CLI session', () => {
        beforeEach(() =>
          createComponent({
            isSidePanelView: true,
            status: 'INPUT_REQUIRED',
            sourceType: 'DUO_CLI_INTERACTIVE',
          }),
        );

        it('replaces the status badge with the CLI label', () => {
          expect(findReadOnlyLabel().text()).toBe('CLI');
          expect(findStatusBadge().exists()).toBe(false);
        });
      });

      describe('when the session is a failed CLI session', () => {
        beforeEach(() =>
          createComponent({
            isSidePanelView: true,
            status: 'FAILED',
            sourceType: 'DUO_CLI_INTERACTIVE',
          }),
        );

        it('keeps the status badge', () => {
          expect(findReadOnlyLabel().exists()).toBe(false);
          expect(findStatusBadge().exists()).toBe(true);
        });
      });

      describe.each`
        sourceType               | readOnly
        ${'DUO_CLI_INTERACTIVE'} | ${true}
        ${'DUO_CLI_RUN'}         | ${false}
      `('when the source type is $sourceType', ({ sourceType, readOnly }) => {
        beforeEach(() => createComponent({ isSidePanelView: true, status: 'RUNNING', sourceType }));

        it(`passes readOnly ${readOnly} to the session actions`, () => {
          expect(findSessionActions().props('readOnly')).toBe(readOnly);
        });
      });
    });

    describe('last updated', () => {
      describe('when updatedAt is a valid date', () => {
        beforeEach(() =>
          createComponent({ isSidePanelView: true, updatedAt: new Date().toISOString() }),
        );

        it('renders the last updated timestamp', () => {
          expect(findLastUpdated().exists()).toBe(true);
        });
      });

      describe.each([
        ['', 'empty'],
        ['not-a-date', 'invalid'],
      ])('when updatedAt is "%s" (%s)', (updatedAt) => {
        beforeEach(() => createComponent({ isSidePanelView: true, updatedAt }));

        it('does not render', () => {
          expect(findLastUpdated().exists()).toBe(false);
        });
      });
    });

    describe('started at', () => {
      describe('when createdAt is a valid date', () => {
        beforeEach(() => createComponent({ isSidePanelView: true, createdAt: VALID_DATE }));

        it('does not render', () => {
          expect(findStartedAt().exists()).toBe(false);
        });
      });
    });

    describe('project name', () => {
      describe('when webPath is provided', () => {
        beforeEach(() =>
          createComponent({
            isSidePanelView: true,
            project: {
              fullPath: 'my-group/my-project',
              webPath: '/my-project',
            },
          }),
        );

        it('renders as a link', () => {
          expect(findProjectName().attributes('href')).toBe('/my-project');
        });

        it('renders the full path with a middle truncation and tooltip', () => {
          expect(findProjectLabel().props()).toMatchObject({
            text: 'my-group / my-project',
            position: 'middle',
            withTooltip: true,
          });
        });

        it('renders the separator dot', () => {
          expect(findProjectSeparator().exists()).toBe(true);
        });

        it('truncates the project path before the username, down to a floor', () => {
          expect([...findProjectName().element.parentElement.classList]).toEqual(
            expect.arrayContaining(['gl-flex-1', 'gl-min-w-20']),
          );
        });
      });

      describe('when webPath is not provided', () => {
        beforeEach(() =>
          createComponent({ isSidePanelView: true, project: { fullPath: 'my-group/my-project' } }),
        );

        it('renders as plain text without a link', () => {
          expect(findProjectLabel().props('text')).toBe('my-group / my-project');
          expect(findProjectName().attributes('href')).toBeUndefined();
        });
      });

      describe('when no project is provided', () => {
        beforeEach(() => createComponent({ isSidePanelView: true }));

        it('does not render', () => {
          expect(findProjectName().exists()).toBe(false);
        });

        it('does not render the separator dot', () => {
          expect(findProjectSeparator().exists()).toBe(false);
        });
      });
    });

    describe('triggered user', () => {
      beforeEach(() =>
        createComponent({
          isSidePanelView: true,
          user: mockUser1,
        }),
      );

      it('passes the user and compact to AgentFlowTriggeredUser', () => {
        expect(findTriggeredUser().props()).toMatchObject({
          user: mockUser1,
          compact: true,
          fullName: false,
        });
      });
    });

    describe('session actions', () => {
      beforeEach(() => {
        createComponent({
          isSidePanelView: true,
          status: 'RUNNING',
          canUpdateWorkflow: true,
          canRestartWorkflow: true,
          isRetrying: true,
          project: { id: 'gid://gitlab/Project/1' },
        });
      });

      it('passes correct props to AgentSessionActions', () => {
        expect(findSessionActions().props()).toMatchObject({
          status: 'RUNNING',
          canUpdateWorkflow: true,
          canRestartWorkflow: true,
          hasProject: true,
          isRetrying: true,
          displayMinimal: true,
        });
      });

      describe('when AgentSessionActions emits cancel-session', () => {
        beforeEach(() => findSessionActions().vm.$emit('cancel-session'));

        it('emits cancel-session', () => {
          expect(wrapper.emitted('cancel-session')).toHaveLength(1);
        });
      });

      describe('when AgentSessionActions emits retry-session', () => {
        beforeEach(() => findSessionActions().vm.$emit('retry-session'));

        it('emits retry-session', () => {
          expect(wrapper.emitted('retry-session')).toHaveLength(1);
        });
      });
    });
  });

  describe.each`
    view            | isSidePanelView
    ${'page'}       | ${false}
    ${'side panel'} | ${true}
  `('latest retry in the $view view', ({ isSidePanelView }) => {
    describe('when the session has been retried', () => {
      beforeEach(() => createComponent({ isSidePanelView, restartedAs: mockRestartedAs }));

      it('renders the retried message', () => {
        expect(findLatestRetry().text()).toBe('Retried. View latest session.');
      });

      it('links to the newest retry', () => {
        expect(findLatestRetryLink().attributes('href')).toBe(mockRestartedAs.webPath);
      });

      describe('when the link is clicked', () => {
        const event = { preventDefault: jest.fn() };

        beforeEach(() => findLatestRetryLink().vm.$emit('click', event));

        it('opens the newest retry in the app', () => {
          expect(event.preventDefault).toHaveBeenCalled();
          expect(mockRouter.push).toHaveBeenCalledWith({
            name: AGENTS_PLATFORM_SHOW_ROUTE,
            params: { id: '42' },
          });
        });
      });

      describe('when the link is clicked with a modifier key', () => {
        const event = { metaKey: true, preventDefault: jest.fn() };

        beforeEach(() => findLatestRetryLink().vm.$emit('click', event));

        it('leaves the click to the browser', () => {
          expect(event.preventDefault).not.toHaveBeenCalled();
          expect(mockRouter.push).not.toHaveBeenCalled();
        });
      });
    });

    describe('when the session has not been retried', () => {
      beforeEach(() => createComponent({ isSidePanelView }));

      it('does not render the retried message', () => {
        expect(findLatestRetry().exists()).toBe(false);
      });
    });
  });
});
