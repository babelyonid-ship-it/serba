import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import { waitForElement } from 'ee_jest/integration/helpers/test_helpers';
import restMergeRequestDiscussionsVariants from './fixture_variants/rest_merge_request_discussions';
import { findNote, mountMergeRequestNotesApp } from './test_setup';

const sessionNotes = restMergeRequestDiscussionsVariants.WITH_AGENT_SESSION.flatMap(
  ({ notes }) => notes,
).filter(({ agent_presence: agentPresence }) => agentPresence);

const findSessionNote = (action) =>
  sessionNotes.find(({ agent_session_action: sessionAction }) => sessionAction === action);

const startedNote = findSessionNote('started');
const sessionDescriptionNote = sessionNotes.find(
  ({ agent_session_action: sessionAction }) => !sessionAction,
);
const personDescriptionNote = restMergeRequestDiscussionsVariants.WITH_AGENT_SESSION.flatMap(
  ({ notes }) => notes,
).find(
  (note) =>
    note.system &&
    note.note === 'changed the description' &&
    !note.agent_presence &&
    note.description_version_id,
);
const failedNote = findSessionNote('failed');
const { agent_name: agentName, user } = startedNote.agent_presence;
const failureReason = failedNote.agent_session_failure_reason;

const findAgentLink = (note) => findNote(note)?.querySelector('[data-testid="agent-link"]');

const findCompareButton = (note) => findNote(note)?.querySelector('[data-testid="compare-btn"]');

const noteText = (note) =>
  findNote(note)?.querySelector('.note-header-info')?.textContent.replace(/\s+/g, ' ') ?? '';

describe('Agent session system notes on the merge request overview', () => {
  setupBeforeEach(async () => {
    setQueryVariant(restMergeRequestDiscussionsVariants).withAgentSession();
    await mountMergeRequestNotesApp();
    await waitForElement(() => findAgentLink(startedNote));
    await waitForElement(() => findAgentLink(failedNote));
    await waitForElement(() => findAgentLink(sessionDescriptionNote));
    await waitForElement(() => findNote(personDescriptionNote));
  });

  it('shows who the session that started was on behalf of', () => {
    expect(noteText(startedNote)).toContain(
      `by ${agentName} started on behalf of @${user.username}`,
    );
  });

  it('shows why the session failed', () => {
    expect(noteText(failedNote)).toContain(
      `by ${agentName} failed (${failureReason}) on behalf of @${user.username}`,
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
