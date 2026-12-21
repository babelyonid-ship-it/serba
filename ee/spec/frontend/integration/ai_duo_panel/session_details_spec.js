import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { AGENT_PLATFORM_SIDE_PANEL_PAGE } from 'ee/ai/duo_agents_platform/constants';
import {
  setFeatureFlags,
  setQueryVariant,
  activateVariant,
} from 'ee_jest/integration/helpers/setup_utils';
import {
  getText,
  screen,
  waitAndClick,
  waitForAssertion,
  waitForElement,
  within,
} from 'ee_jest/integration/helpers/test_helpers';
import { agentFlowVariants } from 'ee_jest/integration/session_details/handlers';
import {
  agentFlowSession,
  expectSessionAction,
  findCancelSessionButton,
  findPlanSection,
  findRetrySessionButton,
  findStatusBadge,
} from 'ee_jest/integration/session_details/test_setup';
import userAgentFlowInboxVariants from './fixture_variants/get_user_agent_flow_inbox';
import {
  buildChatConfiguration,
  findChatToggle,
  findSessionsToggle,
  mountAISidebar,
  setupDuoChatTest,
  teardownDuoChatTest,
} from './test_support/test_setup';
import { installDuoAIPanelHandlers } from './test_support/api_handlers';

const findDetailsOverlayToggle = () => screen.queryByTestId('details-overlay-toggle');
const findOverlaySessionId = () => screen.queryByTestId('session-id');

const findInboxSessionLink = (title) => {
  const list = screen.queryByTestId('all-flow-list');
  const rowTitle = list
    ? within(list)
        .queryAllByTestId('item-title')
        .find((el) => getText(el) === title)
    : null;
  return rowTitle?.closest('a') ?? null;
};

const openSessionFromInbox = async (variant) => {
  setQueryVariant(userAgentFlowInboxVariants).withSessionDetails();
  activateVariant(agentFlowVariants.query, variant);
  mountAISidebar({
    chatConfiguration: buildChatConfiguration(),
    namespace: AGENT_PLATFORM_SIDE_PANEL_PAGE,
  });

  await waitAndClick(findChatToggle);
  await waitAndClick(findSessionsToggle);
  await waitAndClick(() => findInboxSessionLink(agentFlowSession(variant).title));
  await waitForElement(findPlanSection);
};

describe('Session details in the GitLab Duo side panel', () => {
  beforeEach(() => {
    setupDuoChatTest();
    installDuoAIPanelHandlers();
    setFeatureFlags({ duoChatRedesign: true });
  });

  afterEach(() => {
    teardownDuoChatTest();
  });

  describe('when the user opens a session from the inbox', () => {
    setupBeforeEach(async () => {
      await openSessionFromInbox('BASE');
    });

    it('keeps the session details collapsed', () => {
      expect(findDetailsOverlayToggle().getAttribute('aria-expanded')).toBe('false');
      expect(findOverlaySessionId()).not.toBeVisible();
    });

    describe('when the "Session details" toggle is clicked', () => {
      beforeEach(async () => {
        await waitAndClick(findDetailsOverlayToggle);
      });

      it('expands the session details', async () => {
        await waitForAssertion(() => {
          expect(findDetailsOverlayToggle().getAttribute('aria-expanded')).toBe('true');
        });
        expect(findOverlaySessionId()).toBeVisible();
        expect(getText(findOverlaySessionId())).toBe(
          String(getIdFromGraphQLId(agentFlowSession('BASE').id)),
        );
      });
    });
  });

  describe.each`
    status         | variant     | statusBadge  | canCancel | canRetry
    ${'a running'} | ${'BASE'}   | ${'Running'} | ${true}   | ${false}
    ${'a failed'}  | ${'FAILED'} | ${'Failed'}  | ${false}  | ${true}
  `(
    'when the user opens $status session from the inbox',
    ({ variant, statusBadge, canCancel, canRetry }) => {
      setupBeforeEach(async () => {
        await openSessionFromInbox(variant);
      });

      it(`shows the "${statusBadge}" status badge`, () => {
        expect(getText(findStatusBadge())).toBe(statusBadge);
      });

      it(`${canCancel ? 'offers' : 'does not offer'} to cancel the session`, () => {
        expectSessionAction(findCancelSessionButton, canCancel);
      });

      it(`${canRetry ? 'offers' : 'does not offer'} to retry the session`, () => {
        expectSessionAction(findRetrySessionButton, canRetry);
      });
    },
  );
});
