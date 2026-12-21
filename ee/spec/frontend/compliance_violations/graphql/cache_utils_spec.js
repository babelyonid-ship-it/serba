import {
  updateCacheAfterCreatingNote,
  updateCacheAfterDeletingNote,
} from 'ee/compliance_violations/graphql/cache_utils';

describe('compliance violations cache utils', () => {
  const mockDiscussion = {
    id: 'gid://gitlab/Discussion/abc123',
    notes: {
      nodes: [
        {
          id: 'gid://gitlab/Note/1',
          body: 'Test note',
          system: false,
        },
      ],
    },
  };

  const mockCurrentData = {
    projectComplianceViolation: {
      id: 'gid://gitlab/ComplianceManagement::Projects::ComplianceViolation/1',
      discussions: {
        nodes: [mockDiscussion],
      },
    },
  };

  describe('updateCacheAfterCreatingNote', () => {
    describe('when newNote is null', () => {
      let result;

      beforeEach(() => {
        result = updateCacheAfterCreatingNote(mockCurrentData, null);
      });

      it('returns current data', () => {
        expect(result).toBe(mockCurrentData);
      });
    });

    describe('when the discussion does not exist', () => {
      let newNote;
      let result;

      beforeEach(() => {
        newNote = {
          id: 'gid://gitlab/Note/2',
          discussion: {
            id: 'gid://gitlab/Discussion/def456',
            notes: {
              nodes: [
                {
                  id: 'gid://gitlab/Note/2',
                  body: 'New note',
                  system: false,
                },
              ],
            },
          },
        };
        result = updateCacheAfterCreatingNote(mockCurrentData, newNote);
      });

      it('adds new discussion', () => {
        expect(result.projectComplianceViolation.discussions.nodes).toHaveLength(2);
        expect(result.projectComplianceViolation.discussions.nodes[1]).toEqual(newNote.discussion);
      });
    });

    describe('when the discussion already exists', () => {
      let result;

      beforeEach(() => {
        const newNote = {
          id: 'gid://gitlab/Note/2',
          discussion: {
            id: mockDiscussion.id,
            notes: {
              nodes: [
                {
                  id: 'gid://gitlab/Note/2',
                  body: 'Reply note',
                  system: false,
                },
              ],
            },
          },
        };
        result = updateCacheAfterCreatingNote(mockCurrentData, newNote);
      });

      it('does not add discussion', () => {
        expect(result.projectComplianceViolation.discussions.nodes).toHaveLength(1);
      });
    });

    describe('when discussions is not present', () => {
      let dataWithoutDiscussions;
      let result;

      beforeEach(() => {
        dataWithoutDiscussions = {
          projectComplianceViolation: {
            id: 'gid://gitlab/ComplianceManagement::Projects::ComplianceViolation/1',
          },
        };
        const newNote = {
          id: 'gid://gitlab/Note/2',
          discussion: {
            id: 'gid://gitlab/Discussion/def456',
          },
        };
        result = updateCacheAfterCreatingNote(dataWithoutDiscussions, newNote);
      });

      it('returns current data', () => {
        expect(result).toEqual(dataWithoutDiscussions);
      });
    });

    describe('when projectComplianceViolation is not present', () => {
      let emptyData;
      let result;

      beforeEach(() => {
        emptyData = {};
        const newNote = {
          id: 'gid://gitlab/Note/2',
          discussion: {
            id: 'gid://gitlab/Discussion/def456',
          },
        };
        result = updateCacheAfterCreatingNote(emptyData, newNote);
      });

      it('returns current data', () => {
        expect(result).toBe(emptyData);
      });
    });
  });

  describe('updateCacheAfterDeletingNote', () => {
    describe('when workItemNoteDeleted is not in subscriptionData', () => {
      let result;

      beforeEach(() => {
        const subscriptionData = { data: {} };
        result = updateCacheAfterDeletingNote(mockCurrentData, subscriptionData);
      });

      it('returns current data', () => {
        expect(result).toBe(mockCurrentData);
      });
    });

    describe('when lastDiscussionNote is true', () => {
      let result;

      beforeEach(() => {
        const subscriptionData = {
          data: {
            workItemNoteDeleted: {
              id: 'gid://gitlab/Note/1',
              discussionId: mockDiscussion.id,
              lastDiscussionNote: true,
            },
          },
        };
        result = updateCacheAfterDeletingNote(mockCurrentData, subscriptionData);
      });

      it('removes entire discussion', () => {
        expect(result.projectComplianceViolation.discussions.nodes).toHaveLength(0);
      });
    });

    describe('when lastDiscussionNote is false', () => {
      let result;

      beforeEach(() => {
        const discussionWithMultipleNotes = {
          id: 'gid://gitlab/Discussion/abc123',
          notes: {
            nodes: [
              { id: 'gid://gitlab/Note/1', body: 'First note' },
              { id: 'gid://gitlab/Note/2', body: 'Second note' },
            ],
          },
        };
        const dataWithMultipleNotes = {
          projectComplianceViolation: {
            id: 'gid://gitlab/ComplianceManagement::Projects::ComplianceViolation/1',
            discussions: {
              nodes: [discussionWithMultipleNotes],
            },
          },
        };
        const subscriptionData = {
          data: {
            workItemNoteDeleted: {
              id: 'gid://gitlab/Note/1',
              discussionId: discussionWithMultipleNotes.id,
              lastDiscussionNote: false,
            },
          },
        };
        result = updateCacheAfterDeletingNote(dataWithMultipleNotes, subscriptionData);
      });

      it('removes only the note', () => {
        expect(result.projectComplianceViolation.discussions.nodes).toHaveLength(1);
        expect(result.projectComplianceViolation.discussions.nodes[0].notes.nodes).toHaveLength(1);
        expect(result.projectComplianceViolation.discussions.nodes[0].notes.nodes[0].id).toBe(
          'gid://gitlab/Note/2',
        );
      });
    });

    describe('when discussion is not found', () => {
      let result;

      beforeEach(() => {
        const subscriptionData = {
          data: {
            workItemNoteDeleted: {
              id: 'gid://gitlab/Note/999',
              discussionId: 'gid://gitlab/Discussion/nonexistent',
              lastDiscussionNote: true,
            },
          },
        };
        result = updateCacheAfterDeletingNote(mockCurrentData, subscriptionData);
      });

      it('returns current data', () => {
        expect(result.projectComplianceViolation.discussions.nodes).toHaveLength(1);
      });
    });

    describe('when projectComplianceViolation is not present', () => {
      let emptyData;
      let result;

      beforeEach(() => {
        emptyData = {};
        const subscriptionData = {
          data: {
            workItemNoteDeleted: {
              id: 'gid://gitlab/Note/1',
              discussionId: 'gid://gitlab/Discussion/abc123',
              lastDiscussionNote: true,
            },
          },
        };
        result = updateCacheAfterDeletingNote(emptyData, subscriptionData);
      });

      it('returns current data', () => {
        expect(result).toBe(emptyData);
      });
    });
  });
});
