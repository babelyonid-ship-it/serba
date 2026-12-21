import workItemNotesAgentSession from 'test_fixtures/graphql/work_items/integration/work_item_notes_by_iid_features_agent_session.query.graphql.json';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import * as testHelpers from 'ee_jest/integration/helpers/test_helpers';
import * as workItemsHelpers from 'ee_jest/integration/work_items/test_helpers';
import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import { workItemNotesByIidFeatures as workItemNotesByIidFeaturesVariants } from 'ee_jest/integration/work_items/fixture_variants';
import {
  setupWorkItemsListApollo,
  createWorkItemsListRouter,
  setupWorkItemsDrawerHooks,
  mountWorkItemsListApp,
} from '../drawer_shared_test_helpers';

setupWorkItemsListApollo();

const sessionNotes =
  workItemNotesAgentSession.data.namespace.workItem.features.notes.discussions.nodes
    .flatMap(({ notes }) => notes.nodes)
    .filter(({ agentPresence }) => agentPresence);

const findSessionNote = (action) =>
  sessionNotes.find(({ agentSessionAction }) => agentSessionAction === action);

const startedNote = findSessionNote('STARTED');
const sessionDescriptionNote = sessionNotes.find(({ agentSessionAction }) => !agentSessionAction);
const personDescriptionNote =
  workItemNotesAgentSession.data.namespace.workItem.features.notes.discussions.nodes
    .flatMap(({ notes }) => notes.nodes)
    .find(
      (note) =>
        note.system &&
        note.body === 'changed the description' &&
        !note.agentPresence &&
        note.systemNoteMetadata?.descriptionVersion?.id,
    );
const failedNote = findSessionNote('FAILED');
const { agentName, user } = startedNote.agentPresence;

const findNote = (note) => document.getElementById(`note_${getIdFromGraphQLId(note.id)}`);
const noteText = (note) =>
  findNote(note)?.querySelector('.note-header-info')?.textContent.replace(/\s+/g, ' ') ?? '';

describe('Agent session system notes on a work item', () => {
  const router = createWorkItemsListRouter();

  setupWorkItemsDrawerHooks();

  const openWorkItem = async () => {
    setQueryVariant(workItemNotesByIidFeaturesVariants).agentSessionSystemNotes();
    mountWorkItemsListApp({ router });
    await testHelpers.waitForElement(workItemsHelpers.findIssueToEdit);
    await workItemsHelpers.selectIssue();
    await testHelpers.waitForElement(() => findNote(failedNote));
  };

  const findAgentLink = (note) => findNote(note)?.querySelector('[data-testid="agent-link"]');
  const findCompareButton = (note) => findNote(note)?.querySelector('[data-testid="compare-btn"]');

  setupBeforeEach(async () => {
    await openWorkItem();
    await testHelpers.waitForElement(() => findAgentLink(startedNote));
    await testHelpers.waitForElement(() => findAgentLink(failedNote));
    await testHelpers.waitForElement(() => findAgentLink(sessionDescriptionNote));
    await testHelpers.waitForElement(() => findNote(personDescriptionNote));
  });

  it('shows who the session that started was on behalf of', () => {
    expect(noteText(startedNote)).toContain(
      `by ${agentName} started on behalf of @${user.username}`,
    );
  });

  it('shows why the session failed', () => {
    expect(noteText(failedNote)).toContain(
      `by ${agentName} failed (${failedNote.agentSessionFailureReason}) on behalf of @${user.username}`,
    );
  });

  it('replaces the stored note text', () => {
    expect(noteText(startedNote)).not.toContain('started session');
  });

  describe('with a description change made inside a session', () => {
    it('shows the agent actor line next to the original text', () => {
      expect(noteText(sessionDescriptionNote)).toContain(
        `by ${agentName} on behalf of @${user.username}`,
      );
      expect(noteText(sessionDescriptionNote)).toContain('changed the description');
    });

    it('keeps the compare control', () => {
      expect(findCompareButton(sessionDescriptionNote)?.textContent).toContain(
        'Compare with previous version',
      );
    });
  });

  describe('with a description change made outside a session', () => {
    it('shows the original text without an actor line', () => {
      expect(noteText(personDescriptionNote)).toContain('changed the description');
      expect(findAgentLink(personDescriptionNote)).toBeNull();
    });

    it('keeps the compare control', () => {
      expect(findCompareButton(personDescriptionNote)?.textContent).toContain(
        'Compare with previous version',
      );
    });
  });
});
