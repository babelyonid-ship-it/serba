import { ASC } from '~/notes/constants';
import {
  isDescriptionSystemNote,
  getTimeDifferenceInMinutes,
  collapseSystemNotes,
} from '~/work_items/notes/collapse_utils';
import { workItemSystemNoteWithMetadata } from '../mock_data';

describe('Work items collapse utils', () => {
  it('checks if a system note is of a description type', () => {
    expect(isDescriptionSystemNote(workItemSystemNoteWithMetadata)).toEqual(true);
  });

  it('returns false when a system note is not a description type', () => {
    expect(isDescriptionSystemNote({ ...workItemSystemNoteWithMetadata, system: false })).toEqual(
      false,
    );
  });

  it('gets the time difference between two notes', () => {
    const anotherSystemNote = {
      ...workItemSystemNoteWithMetadata,
      createdAt: '2023-05-06T07:19:37Z',
    };

    // kept the dates 24 hours apart so 24 * 60 mins = 1440
    expect(getTimeDifferenceInMinutes(workItemSystemNoteWithMetadata, anotherSystemNote)).toEqual(
      1440,
    );
  });

  describe('collapseSystemNotes with notes from agent sessions', () => {
    const descriptionNote = (id, minute, agentPresence = null) => ({
      notes: {
        nodes: [
          {
            ...workItemSystemNoteWithMetadata,
            id,
            author: { id: 'gid://gitlab/User/1' },
            createdAt: `2023-05-05T07:${minute}:00Z`,
            systemNoteMetadata: { descriptionVersion: { id, deleted: false } },
            agentPresence,
          },
        ],
      },
    });
    const noteIds = (collapsed) => collapsed.map(({ notes }) => notes.nodes[0].id);

    it('does not collapse a session note into a note the same person made themselves', () => {
      const notes = [
        descriptionNote(1, '28'),
        descriptionNote(2, '30', { sessionId: 'gid://gitlab/Ai::DuoWorkflows::Workflow/42' }),
        descriptionNote(3, '32'),
      ];

      expect(noteIds(collapseSystemNotes(notes))).toEqual([1, 2, 3]);
    });

    it('collapses notes from the same session', () => {
      const sessionId = 'gid://gitlab/Ai::DuoWorkflows::Workflow/42';
      const notes = [
        descriptionNote(1, '28', { sessionId }),
        descriptionNote(2, '30', { sessionId }),
      ];
      const collapsed = collapseSystemNotes(notes);

      expect(noteIds(collapsed)).toEqual([2]);
      expect(collapsed[0].notes.nodes[0].systemNoteMetadata.descriptionVersion.startVersionId).toBe(
        1,
      );
    });

    it('does not collapse notes from different sessions', () => {
      const notes = [
        descriptionNote(1, '28', { sessionId: 'gid://gitlab/Ai::DuoWorkflows::Workflow/42' }),
        descriptionNote(2, '30', { sessionId: 'gid://gitlab/Ai::DuoWorkflows::Workflow/43' }),
      ];

      expect(noteIds(collapseSystemNotes(notes))).toEqual([1, 2]);
    });
  });

  describe('collapseSystemNotes with separate description versions', () => {
    const buildMinuteApartDescriptionNote = (index) => ({
      notes: {
        nodes: [
          {
            ...workItemSystemNoteWithMetadata,
            id: `gid://gitlab/Note/${index}`,
            createdAt: `2023-05-05T07:1${index}:00Z`,
            systemNoteMetadata: {
              ...workItemSystemNoteWithMetadata.systemNoteMetadata,
              descriptionVersion: {
                ...workItemSystemNoteWithMetadata.systemNoteMetadata.descriptionVersion,
                id: `gid://gitlab/DescriptionVersion/${index}`,
              },
            },
          },
        ],
      },
    });
    const notes = [1, 2, 3].map((index) => buildMinuteApartDescriptionNote(index));
    const collapsedNoteIds = (separateVersionIds) =>
      collapseSystemNotes(notes, ASC, separateVersionIds).map(
        ({ notes: { nodes } }) => nodes[0].id,
      );

    it.each`
      scenario                                           | separateVersionIds                       | noteIds
      ${'merges them into the last one'}                 | ${[]}                                    | ${['gid://gitlab/Note/3']}
      ${'keeps a separate change apart from earlier'}    | ${['gid://gitlab/DescriptionVersion/3']} | ${['gid://gitlab/Note/2', 'gid://gitlab/Note/3']}
      ${'keeps later changes apart from a separate one'} | ${['gid://gitlab/DescriptionVersion/1']} | ${['gid://gitlab/Note/1', 'gid://gitlab/Note/3']}
      ${'keeps a separate change in the middle apart'}   | ${['gid://gitlab/DescriptionVersion/2']} | ${['gid://gitlab/Note/1', 'gid://gitlab/Note/2', 'gid://gitlab/Note/3']}
    `('$scenario', ({ separateVersionIds, noteIds }) => {
      expect(collapsedNoteIds(separateVersionIds)).toEqual(noteIds);
    });
  });
});
