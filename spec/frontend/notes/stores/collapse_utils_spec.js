import {
  isDescriptionSystemNote,
  getTimeDifferenceMinutes,
  collapseSystemNotes,
} from '~/notes/stores/collapse_utils';
import { notesWithDescriptionChanges, collapsedSystemNotes } from '../mock_data';

describe('Collapse utils', () => {
  const mockSystemNote = {
    note: 'changed the description',
    note_html: '<p dir="auto">changed the description</p>',
    system: true,
    created_at: '2018-05-14T21:28:00.000Z',
  };

  it('checks if a system note is of a description type', () => {
    expect(isDescriptionSystemNote(mockSystemNote)).toEqual(true);
  });

  describe('when a system note is not a description type', () => {
    it('returns false', () => {
      expect(isDescriptionSystemNote({ ...mockSystemNote, note: 'foo' })).toEqual(false);
    });
  });

  it('gets the time difference between two notes', () => {
    const anotherSystemNote = {
      created_at: '2018-05-14T21:33:00.000Z',
    };

    expect(getTimeDifferenceMinutes(mockSystemNote, anotherSystemNote)).toEqual(5);
  });

  it('collapses all description system notes made within 10 minutes or less from each other', () => {
    expect(collapseSystemNotes(notesWithDescriptionChanges)).toEqual(collapsedSystemNotes);
  });

  describe('with notes from agent sessions', () => {
    const descriptionNote = (id, minute, agentPresence) => ({
      notes: [
        {
          ...mockSystemNote,
          id,
          author: { id: 1 },
          created_at: `2018-05-14T21:${minute}:00.000Z`,
          description_version_id: id,
          agent_presence: agentPresence,
        },
      ],
    });
    const noteIds = (collapsed) => collapsed.map(({ notes }) => notes[0].id);

    it.each([
      [
        'a session note between notes the same person made themselves',
        [
          descriptionNote(1, '28'),
          descriptionNote(2, '30', { session_id: 42 }),
          descriptionNote(3, '32'),
        ],
        [1, 2, 3],
      ],
      [
        'notes from different sessions',
        [
          descriptionNote(1, '28', { session_id: 42 }),
          descriptionNote(2, '30', { session_id: 43 }),
        ],
        [1, 2],
      ],
    ])('does not collapse %s', (_, notes, expectedIds) => {
      expect(noteIds(collapseSystemNotes(notes))).toEqual(expectedIds);
    });

    it('collapses notes from the same session', () => {
      const notes = [
        descriptionNote(1, '28', { session_id: 42 }),
        descriptionNote(2, '30', { session_id: 42 }),
      ];
      const collapsed = collapseSystemNotes(notes);

      expect(noteIds(collapsed)).toEqual([2]);
      expect(collapsed[0].notes[0].start_description_version_id).toBe(1);
    });
  });
});
