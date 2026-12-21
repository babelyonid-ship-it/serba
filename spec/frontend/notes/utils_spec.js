import { HTTP_STATUS_UNPROCESSABLE_ENTITY, HTTP_STATUS_BAD_REQUEST } from '@gitlab/frontend-utils';
import { sprintf } from '~/locale';
import {
  updateNoteErrorMessage,
  getNoteFormErrorMessages,
  shouldRenderAsDuoSystemNote,
  findStartedNoteForReply,
} from '~/notes/utils';
import { COMMENT_FORM, UPDATE_COMMENT_FORM } from '~/notes/i18n';

describe('note utils', () => {
  describe('updateNoteErrorMessage', () => {
    describe('with server error', () => {
      it('returns error message with server error', () => {
        const error = 'Error 1 and error 2';
        const errorMessage = updateNoteErrorMessage({ response: { data: { errors: error } } });

        expect(errorMessage).toEqual(sprintf(UPDATE_COMMENT_FORM.error, { reason: error }));
      });
    });

    describe('without server error', () => {
      it('returns generic error message', () => {
        const errorMessage = updateNoteErrorMessage(null);

        expect(errorMessage).toEqual(UPDATE_COMMENT_FORM.defaultError);
      });
    });
  });

  describe('getNoteFormErrorMessages', () => {
    let response;

    describe('when quick actions error messages are present', () => {
      beforeEach(() => {
        response = {
          status: HTTP_STATUS_UNPROCESSABLE_ENTITY,
          data: {
            quick_actions_status: {
              error_messages: ['Error 1', 'Error 2'],
            },
          },
        };
      });

      it('returns quick actions error messages', () => {
        expect(getNoteFormErrorMessages(response)).toEqual(['Error 1', 'Error 2']);
      });
    });

    describe('when errors field exists', () => {
      beforeEach(() => {
        response = {
          status: HTTP_STATUS_UNPROCESSABLE_ENTITY,
          data: {
            errors: 'Something went wrong',
          },
        };
      });

      it('returns formatted error', () => {
        expect(getNoteFormErrorMessages(response)).toEqual([
          sprintf(COMMENT_FORM.error, { reason: 'Something went wrong' }),
        ]);
      });
    });

    it('returns default error for non-422 status', () => {
      response = {
        status: HTTP_STATUS_BAD_REQUEST,
        data: { errors: 'Some error' },
      };

      expect(getNoteFormErrorMessages(response)).toEqual([
        COMMENT_FORM.GENERIC_UNSUBMITTABLE_NETWORK,
      ]);
    });

    describe('when custom messages are provided', () => {
      let messages;

      beforeEach(() => {
        response = {
          status: HTTP_STATUS_UNPROCESSABLE_ENTITY,
          data: { errors: 'Custom error' },
        };
        messages = {
          error: 'Custom: %{reason}',
          defaultError: 'Custom default',
        };
      });

      it('uses custom messages', () => {
        expect(getNoteFormErrorMessages(response, messages)).toEqual([
          sprintf('Custom: %{reason}', { reason: 'Custom error' }),
        ]);
      });
    });

    describe('when no response', () => {
      let messages;

      beforeEach(() => {
        messages = { defaultError: 'Custom default error' };
      });

      it('returns custom default error', () => {
        expect(getNoteFormErrorMessages(null, messages)).toEqual(['Custom default error']);
      });
    });

    describe('when response is null', () => {
      it('returns default error', () => {
        expect(getNoteFormErrorMessages(null)).toEqual([
          COMMENT_FORM.GENERIC_UNSUBMITTABLE_NETWORK,
        ]);
      });
    });
  });

  describe('shouldRenderAsDuoSystemNote', () => {
    it.each`
      description                                      | note                                                                                                     | expected
      ${'duo mention note (duo_session_status set)'}   | ${{ system: true, duo_session_status: 'running', author: {} }}                                           | ${true}
      ${'duo mention note (duo_session_status null)'}  | ${{ system: true, duo_session_status: null, author: {} }}                                                | ${true}
      ${'duo mention note despite comment-dots icon'}  | ${{ system: true, duo_session_status: 'running', system_note_icon_name: 'comment-dots', author: {} }}    | ${true}
      ${'duo code review progress note (bot author)'}  | ${{ system: true, author: { user_type: 'duo_code_review_bot' } }}                                        | ${true}
      ${'duo bot cross-reference note (comment-dots)'} | ${{ system: true, system_note_icon_name: 'comment-dots', author: { user_type: 'duo_code_review_bot' } }} | ${false}
      ${'duo bot approval note (check)'}               | ${{ system: true, system_note_icon_name: 'check', author: { user_type: 'duo_code_review_bot' } }}        | ${false}
      ${'duo bot approval note (error)'}               | ${{ system: true, system_note_icon_name: 'error', author: { user_type: 'duo_code_review_bot' } }}        | ${false}
      ${'plain system note'}                           | ${{ system: true, author: { user_type: 'human' } }}                                                      | ${false}
      ${'non-system note with duo_session_status'}     | ${{ system: false, duo_session_status: 'running', author: {} }}                                          | ${false}
      ${'undefined note'}                              | ${undefined}                                                                                             | ${false}
    `('returns $expected for $description', ({ note, expected }) => {
      expect(shouldRenderAsDuoSystemNote(note)).toBe(expected);
    });
  });

  describe('findStartedNoteForReply', () => {
    const startedNote = {
      id: 'started-1',
      system: true,
      duo_session_status: 'running',
      discussion_id: 'disc-1',
      author: { id: 101 },
    };
    const replyNote = {
      id: 'reply-1',
      system: false,
      discussion_id: 'disc-1',
      author: { id: 101 },
    };
    const discussions = [{ id: 'disc-1', notes: [startedNote] }];

    describe('when a reply and a matching started note share a discussion', () => {
      it('returns the started note', () => {
        expect(findStartedNoteForReply([replyNote], discussions)).toBe(startedNote);
      });
    });

    describe('when duo_session_status is null (key present but null)', () => {
      let startedNoteNullStatus;
      let discussionsWithNull;

      beforeEach(() => {
        startedNoteNullStatus = { ...startedNote, duo_session_status: null };
        discussionsWithNull = [{ id: 'disc-1', notes: [startedNoteNullStatus] }];
      });

      it('returns the started note', () => {
        expect(findStartedNoteForReply([replyNote], discussionsWithNull)).toBe(
          startedNoteNullStatus,
        );
      });
    });

    it('returns the Duo Code Review chat progress note (duo_code_review_bot system note, no duo_session_status)', () => {
      const progressNote = {
        id: 'progress-1',
        system: true,
        author: { id: 999, user_type: 'duo_code_review_bot' },
        discussion_id: 'disc-1',
      };
      const botReply = {
        id: 'bot-reply-1',
        system: false,
        author: { id: 999, user_type: 'duo_code_review_bot' },
        discussion_id: 'disc-1',
      };
      const discussionsWithProgress = [{ id: 'disc-1', notes: [progressNote] }];

      expect(findStartedNoteForReply([botReply], discussionsWithProgress)).toBe(progressNote);
    });

    describe('when a human reply arrives in the same discussion', () => {
      let humanReply;

      beforeEach(() => {
        humanReply = {
          id: 'human-reply-1',
          system: false,
          discussion_id: 'disc-1',
          author: { id: 7, user_type: 'human' },
        };
      });

      it('does not remove the started note', () => {
        expect(findStartedNoteForReply([humanReply], discussions)).toBeNull();
      });
    });

    describe('when only ordinary (non-Duo) comments arrive', () => {
      let ordinaryNote;
      let discussionsWithoutStarted;

      beforeEach(() => {
        ordinaryNote = { id: 'ordinary-1', system: false, discussion_id: 'disc-1' };
        discussionsWithoutStarted = [
          { id: 'disc-1', notes: [{ id: 'plain-system', system: true }] },
        ];
      });

      it('returns null and does not treat every non-system note as a Duo reply', () => {
        expect(findStartedNoteForReply([ordinaryNote], discussionsWithoutStarted)).toBeNull();
      });
    });

    describe('when no started note is present in the discussion', () => {
      let discussionsWithoutStarted;

      beforeEach(() => {
        discussionsWithoutStarted = [{ id: 'disc-1', notes: [{ id: 'other', system: true }] }];
      });

      it('returns null', () => {
        expect(findStartedNoteForReply([replyNote], discussionsWithoutStarted)).toBeNull();
      });
    });

    describe('when the incoming notes list is empty', () => {
      it('returns null', () => {
        expect(findStartedNoteForReply([], discussions)).toBeNull();
      });
    });

    describe('when an author-less reply lands in an unloaded discussion', () => {
      let noteInOtherDiscussion;

      beforeEach(() => {
        noteInOtherDiscussion = { id: 'reply-2', system: false, discussion_id: 'disc-99' };
      });

      it('returns null', () => {
        expect(findStartedNoteForReply([noteInOtherDiscussion], discussions)).toBeNull();
      });
    });

    describe('when a same-author reply lands in an unloaded discussion (Duo Code Review path)', () => {
      let progressNote;
      let botReply;
      let discussionsWithProgress;

      beforeEach(() => {
        progressNote = {
          id: 'progress-1',
          system: true,
          author: { id: 999, user_type: 'duo_code_review_bot' },
          discussion_id: 'disc-1',
        };
        // Review output lands in a brand-new diff discussion not yet loaded on the
        // frontend, so the reply's discussion_id matches no loaded discussion.
        botReply = {
          id: 'bot-reply-1',
          system: false,
          author: { id: 999, user_type: 'duo_code_review_bot' },
          discussion_id: 'disc-unloaded',
        };
        discussionsWithProgress = [{ id: 'disc-1', notes: [progressNote] }];
      });

      it('returns the standalone started note', () => {
        expect(findStartedNoteForReply([botReply], discussionsWithProgress)).toBe(progressNote);
      });
    });

    describe('when a same-author reply lands in an unloaded discussion with no started note loaded', () => {
      let botReply;
      let discussionsWithoutProgress;

      beforeEach(() => {
        // The progress note has already been removed from frontend state, so the
        // fallback scan across all discussions must not produce a false positive.
        botReply = {
          id: 'bot-reply-2',
          system: false,
          author: { id: 999, user_type: 'duo_code_review_bot' },
          discussion_id: 'disc-unloaded',
        };
        discussionsWithoutProgress = [{ id: 'disc-1', notes: [{ id: 'plain', system: true }] }];
      });

      it('returns null', () => {
        expect(findStartedNoteForReply([botReply], discussionsWithoutProgress)).toBeNull();
      });
    });

    describe('when a human reply lands in an unloaded discussion', () => {
      let humanReply;

      beforeEach(() => {
        humanReply = {
          id: 'human-reply-2',
          system: false,
          discussion_id: 'disc-unloaded',
          author: { id: 7, user_type: 'human' },
        };
      });

      it('does not remove the started note', () => {
        expect(findStartedNoteForReply([humanReply], discussions)).toBeNull();
      });
    });

    describe('when searching for a reply', () => {
      let incomingSystemNote;

      beforeEach(() => {
        incomingSystemNote = { id: 'sys-1', system: true, discussion_id: 'disc-1' };
      });

      it('ignores system notes in the incoming batch', () => {
        expect(findStartedNoteForReply([incomingSystemNote], discussions)).toBeNull();
      });
    });
  });
});
