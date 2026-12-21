import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlCollapse } from '@gitlab/ui';
import { createMockSubscription } from 'mock-apollo-client';
import gql from 'graphql-tag';
import createMockApollo from 'helpers/mock_apollo_helper';
import { config as issuableClientConfig } from '~/graphql_shared/issuable_default_client';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { useLocalStorageSpy } from 'helpers/local_storage_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import DuoQuestionNote from 'ee/work_items/components/notes/duo_question_note.vue';
import DuoCustomAnswerInput from 'ee/work_items/components/notes/duo_custom_answer_input.vue';
import DuoMultiSelectOptions from 'ee/work_items/components/notes/duo_multi_select_options.vue';
import DuoQuestionDescriptionDiff from 'ee/work_items/components/notes/duo_question_description_diff.vue';
import DuoQuestionDescriptionUpdate from 'ee/work_items/components/notes/duo_question_description_update.vue';
import DuoSingleSelectOptions from 'ee/work_items/components/notes/duo_single_select_options.vue';
import createNoteMutation from '~/work_items/graphql/notes/create_work_item_note.mutation.graphql';
import toggleResolveDiscussionMutation from '~/work_items/graphql/notes/toggle_work_item_note_resolve_discussion.mutation.graphql';
import decisionLogQuery from 'ee/work_items/components/decision_log/graphql/decision_log.query.graphql';
import workItemDescriptionUpdatedSubscription from 'ee/work_items/graphql/work_item_description_updated.subscription.graphql';
import {
  resolveDuoQuestionDecision,
  updateDuoQuestionDecision,
} from 'ee/work_items/utils/duo_question_decision';
import {
  createWorkItemNoteResponse,
  mockToggleResolveDiscussionResponse,
} from 'ee_jest/work_items/mock_data';
import {
  buildMockDecision,
  decisionLogResponse,
  mockWorkItemId,
} from 'ee_jest/work_items/components/decision_log/mock_data';

jest.mock('ee/work_items/utils/duo_question_decision', () => ({
  resolveDuoQuestionDecision: jest.fn(),
  updateDuoQuestionDecision: jest.fn(),
}));

Vue.use(VueApollo);

const fenced = (payload) => `Which cutover approach should we use?

\`\`\`json:duo-question
${JSON.stringify(payload)}
\`\`\``;

// Most cases vary only the options of a closed question.
const closedBody = (options) => fenced({ type: 'closed', question: 'Which?', options });

const OPTIONS = [
  { id: 'hard_removal', label: 'Hard removal', description: 'One patch.' },
  { id: 'staged', label: 'Staged deprecation', recommended: true },
];
const CLOSED_QUESTION = closedBody(OPTIONS);
const MULTI_QUESTION = fenced({
  type: 'closed',
  question: 'Which SAML 2.0 capabilities are in scope?',
  multiple: true,
  options: [
    { id: 'sp_sso', label: 'SP-initiated SSO', recommended: true },
    { id: 'jit', label: 'Just-in-time provisioning', recommended: true },
    { id: 'idp_sso', label: 'IdP-initiated SSO' },
  ],
});

const NOTE_ID = 'gid://gitlab/Note/7';
const WORK_ITEM_ID = 'gid://gitlab/WorkItem/1';
const DISCUSSION_ID = 'gid://gitlab/Discussion/abc';
const FULL_PATH = 'group/project';
const WORK_ITEM_IID = '1';
const CURRENT_USER_ID = 5;

describe('DuoQuestionNote', () => {
  useLocalStorageSpy();

  let wrapper;
  let mockApollo;
  let createNoteHandler;
  let resolveHandler;
  let decisionLogHandler;
  let subscriptionHandler;
  let subscription;

  const createComponent = ({
    body = CLOSED_QUESTION,
    replies = [],
    isDiscussionResolved = false,
    isDiscussionResolvable = true,
    canReply = true,
    internal = false,
    decisions = [],
    getDescriptionVersionNote,
    mountFn = shallowMountExtended,
    attachTo,
    cacheOptions,
  } = {}) => {
    createNoteHandler = jest.fn().mockResolvedValue(createWorkItemNoteResponse());
    resolveHandler = jest.fn().mockResolvedValue(mockToggleResolveDiscussionResponse);
    decisionLogHandler = jest.fn().mockResolvedValue(decisionLogResponse(decisions));
    // A fresh mock per subscribe, since mock-apollo-client warns when one is reused.
    subscriptionHandler = jest.fn(() => {
      subscription = createMockSubscription();
      return subscription;
    });

    mockApollo = createMockApollo(
      [
        [createNoteMutation, createNoteHandler],
        [toggleResolveDiscussionMutation, resolveHandler],
        [decisionLogQuery, decisionLogHandler],
        [workItemDescriptionUpdatedSubscription, subscriptionHandler],
      ],
      {},
      cacheOptions,
    );
    wrapper = mountFn(DuoQuestionNote, {
      attachTo,
      provide: getDescriptionVersionNote ? { getDescriptionVersionNote } : {},
      // Shallow stubs keep `focus()`, which the note calls when changing an answer.
      stubs:
        mountFn === shallowMountExtended
          ? {
              DuoMultiSelectOptions: stubComponent(DuoMultiSelectOptions),
              DuoSingleSelectOptions: stubComponent(DuoSingleSelectOptions),
            }
          : {},
      apolloProvider: mockApollo,
      propsData: {
        note: { id: NOTE_ID, body, internal },
        workItemId: WORK_ITEM_ID,
        workItemIid: WORK_ITEM_IID,
        fullPath: FULL_PATH,
        discussionId: DISCUSSION_ID,
        replies,
        isDiscussionResolved,
        isDiscussionResolvable,
        canReply,
      },
    });
  };

  const findCard = () => wrapper.findByTestId('duo-question-note');
  const findCustomAnswerInput = () => wrapper.findComponent(DuoCustomAnswerInput);
  const findSingleSelect = () => wrapper.findComponent(DuoSingleSelectOptions);
  const findMultiSelect = () => wrapper.findComponent(DuoMultiSelectOptions);
  const findAnswer = () => wrapper.findByTestId('duo-answer');
  const findAnswers = () => wrapper.findAllByTestId('duo-answer');
  const findSubmit = () => wrapper.findComponentByTestId('duo-question-submit');
  const findOptionsToggle = () => wrapper.findComponentByTestId('duo-question-options-toggle');
  const findCollapse = () => wrapper.findComponent(GlCollapse);
  const findChangeAnswer = () => wrapper.findComponentByTestId('duo-question-change-answer');
  const findCancelChange = () => wrapper.findComponentByTestId('duo-question-cancel-change');
  const findDescriptionUpdate = () => wrapper.findComponent(DuoQuestionDescriptionUpdate);
  const findDescriptionDiff = () => wrapper.findComponent(DuoQuestionDescriptionDiff);
  const findDescriptionStatus = () => wrapper.findByTestId('duo-question-description-status');
  const findDescriptionUpdated = () => wrapper.findByTestId('duo-question-description-updated');
  const answerText = () => (findAnswer().exists() ? findAnswer().text() : null);
  const asReplies = (bodies) => bodies.map((body) => ({ body }));
  // The option rows live in their own components, so the note only sees a choice.
  const chooseOption = async (index) => {
    await findSingleSelect().vm.$emit('select', OPTIONS[index]);
    await waitForPromises();
  };

  describe('when a closed question is present', () => {
    beforeEach(() => createComponent());

    it('hands the parsed options to the single-select rows', () => {
      expect(findSingleSelect().props('options')).toEqual([
        {
          id: 'hard_removal',
          label: 'Hard removal',
          description: 'One patch.',
          recommended: false,
        },
        { id: 'staged', label: 'Staged deprecation', description: '', recommended: true },
      ]);
      expect(findMultiSelect().exists()).toBe(false);
    });

    it('renders no answer until one is chosen', () => {
      expect(findAnswer().exists()).toBe(false);
    });
  });

  describe('answering in your own words', () => {
    const RATIONALE = 'We already ship a per-IP limiter, so neither option fits.';
    const ANSWER_BODY = `${RATIONALE}\n\n<!-- duo-answer: rejected -->`;
    const DRAFT_KEY = `autosave/${DISCUSSION_ID}-duo-answer`;
    // The input owns the answer being written, so the note only sees a finished one.
    const submitCustom = async (answer = RATIONALE) => {
      await findCustomAnswerInput().vm.$emit('submit', answer);
      await waitForPromises();
    };

    beforeEach(() => createComponent());

    it('offers the input alongside the options, keyed apart from the reply box', () => {
      expect(findCustomAnswerInput().props('draftKey')).toBe(`${DISCUSSION_ID}-duo-answer`);
      expect(findCustomAnswerInput().props('inputId')).toBe(`duo-custom-answer-${NOTE_ID}`);
      expect(findSingleSelect().exists()).toBe(true);
    });

    it('posts and resolves, marking the answer as custom', async () => {
      await submitCustom();

      expect(createNoteHandler).toHaveBeenCalledWith({
        input: {
          noteableId: WORK_ITEM_ID,
          discussionId: DISCUSSION_ID,
          body: ANSWER_BODY,
          internal: false,
        },
      });
      expect(resolveHandler).toHaveBeenCalledWith({ id: DISCUSSION_ID, resolve: true });
      expect(findSingleSelect().exists()).toBe(false);
      expect(findCustomAnswerInput().exists()).toBe(false);
      expect(answerText()).toBe(RATIONALE);
    });

    it('tells the input it is busy while the answer is in flight', async () => {
      findCustomAnswerInput().vm.$emit('submit', RATIONALE);
      await nextTick();

      expect(findCustomAnswerInput().props('disabled')).toBe(true);
      expect(findCustomAnswerInput().props('submitting')).toBe(true);
    });

    // The note discards the draft itself, because by this point Apollo has re-rendered
    // it into its answered state and the input is no longer mounted.
    it('discards the draft once the answer is posted', async () => {
      localStorage.setItem(DRAFT_KEY, RATIONALE);
      await submitCustom();

      expect(localStorage.getItem(DRAFT_KEY)).toBeNull();
    });

    describe('when posting fails', () => {
      beforeEach(async () => {
        localStorage.setItem(DRAFT_KEY, RATIONALE);
        createNoteHandler.mockRejectedValue(new Error('nope'));
        await submitCustom();
      });

      it('keeps the draft, so the answer is not lost', () => {
        expect(localStorage.getItem(DRAFT_KEY)).toBe(RATIONALE);
      });
    });

    it('recovers a custom answer from the thread after a reload', () => {
      createComponent({ replies: asReplies([ANSWER_BODY]), isDiscussionResolved: true });

      expect(findCollapse().props('visible')).toBe(false);
      expect(answerText()).toBe(RATIONALE);
    });
  });

  describe('when the question accepts several answers', () => {
    // Every checkbox shares one array model, so a change emits the whole selection.
    const tick = (ids) => {
      findMultiSelect().vm.$emit('input', ids);
      return nextTick();
    };
    const submitSelection = async (ids) => {
      await tick(ids);
      findSubmit().vm.$emit('click');
      await waitForPromises();
    };

    beforeEach(() => createComponent({ body: MULTI_QUESTION }));

    it('renders in its multi-select shape, so nothing settles on the first click', () => {
      expect(findMultiSelect().props('options')).toHaveLength(3);
      expect(findSingleSelect().exists()).toBe(false);
      expect(findCustomAnswerInput().props('multiple')).toBe(true);
    });

    it('keeps submit disabled until something is ticked', async () => {
      expect(findSubmit().props('disabled')).toBe(true);

      await tick(['jit']);

      expect(findSubmit().props('disabled')).toBe(false);
    });

    // Bodies name the choices in the order the question offered them, not the order they
    // were ticked, so the reply reads the way the card does.
    it.each`
      scenario                        | ticked                   | typed                    | body                                                                                         | answers
      ${'options alone'}              | ${['idp_sso', 'sp_sso']} | ${''}                    | ${'- SP-initiated SSO\n- IdP-initiated SSO\n\n<!-- duo-answer: sp_sso,idp_sso -->'}          | ${['SP-initiated SSO', 'IdP-initiated SSO']}
      ${'options and a typed answer'} | ${['jit']}               | ${'Single logout (SLO)'} | ${'- Just-in-time provisioning\n- Single logout (SLO)\n\n<!-- duo-answer: jit,rejected -->'} | ${['Just-in-time provisioning', 'Single logout (SLO)']}
    `(
      'sends $scenario as one reply, resolves, and lists what was answered',
      async ({ ticked, typed, body, answers }) => {
        if (typed) await findCustomAnswerInput().vm.$emit('change', typed);
        await submitSelection(ticked);

        expect(createNoteHandler).toHaveBeenCalledWith({
          input: { noteableId: WORK_ITEM_ID, discussionId: DISCUSSION_ID, body, internal: false },
        });
        expect(resolveHandler).toHaveBeenCalledWith({ id: DISCUSSION_ID, resolve: true });
        expect(findMultiSelect().exists()).toBe(false);
        expect(findAnswers().wrappers.map((w) => w.text())).toEqual(answers);
      },
    );

    describe('when option is clicked', () => {
      const selectedOption = () =>
        wrapper
          .findAll('[data-testid="duo-question-option"] input[type="checkbox"]')
          .wrappers.filter((box) => box.element.checked).length;

      beforeEach(() => {
        wrapper = mountExtended(DuoQuestionNote, {
          apolloProvider: createMockApollo([
            [createNoteMutation, jest.fn().mockResolvedValue(createWorkItemNoteResponse())],
            [
              toggleResolveDiscussionMutation,
              jest.fn().mockResolvedValue(mockToggleResolveDiscussionResponse),
            ],
          ]),
          propsData: {
            note: { id: NOTE_ID, body: MULTI_QUESTION, internal: false },
            workItemId: WORK_ITEM_ID,
            workItemIid: WORK_ITEM_IID,
            fullPath: FULL_PATH,
            discussionId: DISCUSSION_ID,
            replies: [],
            isDiscussionResolved: false,
            isDiscussionResolvable: true,
            canReply: true,
          },
        });
      });

      it('toggles on a click on the label instead of the checkbox', async () => {
        await wrapper.findAll('[data-testid="duo-question-option"] label').at(0).trigger('click');
        expect(selectedOption()).toBe(1);

        await wrapper.findAll('[data-testid="duo-question-option"] label').at(1).trigger('click');
        expect(selectedOption()).toBe(2);
      });
    });

    // A reload has no component state, so the answers come back out of the reply. The
    // labels are read from its bullets, since a typed answer exists nowhere else.
    it('recovers every answer from the thread after a reload', () => {
      createComponent({
        body: MULTI_QUESTION,
        replies: asReplies([
          '- SP-initiated SSO\n- Single logout (SLO)\n\n<!-- duo-answer: sp_sso,rejected -->',
        ]),
        isDiscussionResolved: true,
      });

      expect(findAnswers().wrappers.map((w) => w.text())).toEqual([
        'SP-initiated SSO',
        'Single logout (SLO)',
      ]);
    });

    describe('when answers have the same label', () => {
      beforeEach(() => {
        createComponent({
          body: MULTI_QUESTION,
          replies: asReplies(['- Same label\n- Same label\n\n<!-- duo-answer: sp_sso,jit -->']),
          isDiscussionResolved: true,
        });
      });

      it('renders separate rows', () => {
        expect(findAnswers().wrappers.map((answer) => answer.text())).toEqual([
          'Same label',
          'Same label',
        ]);
      });
    });
  });

  describe('when nothing is renderable', () => {
    describe.each`
      scenario                                            | props
      ${'the parser finds no question'}                   | ${{ body: 'Just an ordinary comment.' }}
      ${'the parser rejects the payload'}                 | ${{ body: '```json:duo-question\n{not json\n```' }}
      ${'the question is open, so nothing can be picked'} | ${{ body: fenced({ type: 'open', question: 'How many users?' }) }}
    `('when $scenario', ({ props }) => {
      beforeEach(() => {
        createComponent(props);
      });

      it('renders nothing', () => {
        expect(findCard().exists()).toBe(false);
      });
    });
  });

  describe('when an option is chosen', () => {
    beforeEach(async () => {
      createComponent();
      await chooseOption(1);
    });

    it('posts the label as a reply, resolves the thread, and shows the answer', () => {
      expect(createNoteHandler).toHaveBeenCalledWith({
        input: {
          noteableId: WORK_ITEM_ID,
          discussionId: DISCUSSION_ID,
          // The id rides along so a later run can tell which option was picked.
          body: 'Staged deprecation\n\n<!-- duo-answer: staged -->',
          internal: false,
        },
      });
      expect(resolveHandler).toHaveBeenCalledWith({ id: DISCUSSION_ID, resolve: true });
      expect(findSingleSelect().exists()).toBe(false);
      expect(findAnswer().text()).toContain('Staged deprecation');
    });
  });

  describe('decision log', () => {
    const answerBody = 'Hard removal\n\n<!-- duo-answer: hard_removal -->';

    it('resolves the decision with the posted reply once the thread is resolved', async () => {
      createComponent();
      // The shared resolve response fails to write to the cache, which reads as a failed resolve.
      resolveHandler.mockResolvedValueOnce({
        data: { discussionToggleResolve: { discussion: null, errors: [] } },
      });
      await chooseOption(0);

      expect(resolveDuoQuestionDecision).toHaveBeenCalledWith({
        apolloClient: expect.any(Object),
        fullPath: FULL_PATH,
        workItemIid: WORK_ITEM_IID,
        discussionId: DISCUSSION_ID,
        questionNote: expect.objectContaining({ id: NOTE_ID }),
        answerNote: {
          id: createWorkItemNoteResponse().data.createNote.note.id,
          body: answerBody,
        },
      });
    });

    describe.each`
      scenario                                | props                                | failing
      ${'the user cannot resolve the thread'} | ${{ isDiscussionResolvable: false }} | ${null}
      ${'the thread was already resolved'}    | ${{ isDiscussionResolved: true }}    | ${null}
      ${'the thread fails to resolve'}        | ${{}}                                | ${'resolve'}
      ${'the answer fails to post'}           | ${{}}                                | ${'createNote'}
    `('when $scenario', ({ props, failing }) => {
      beforeEach(async () => {
        createComponent(props);
        const handlers = { resolve: resolveHandler, createNote: createNoteHandler };
        handlers[failing]?.mockRejectedValueOnce(new Error('nope'));
        await chooseOption(0);
      });

      it('leaves the decision alone', () => {
        expect(resolveDuoQuestionDecision).not.toHaveBeenCalled();
      });
    });
  });

  describe('when the thread already carries an answer', () => {
    // A reload has no component state to fall back on, so the answer has to come
    // back out of the reply that carries it.
    describe.each`
      scenario                       | markerId          | answer            | toggle
      ${'matches an offered option'} | ${'hard_removal'} | ${'Hard removal'} | ${'Show other suggested answers'}
      ${'matches no offered option'} | ${'nope'}         | ${null}           | ${'Show suggested answers'}
    `('when the marker $scenario', ({ markerId, answer, toggle }) => {
      beforeEach(() => {
        createComponent({
          replies: asReplies([`some reply\n\n<!-- duo-answer: ${markerId} -->`]),
          isDiscussionResolved: true,
        });
      });

      it('shows the matching answer and options toggle', () => {
        expect(answerText()).toBe(answer);
        expect(findOptionsToggle().text()).toBe(toggle);
      });
    });

    // Threads collect ordinary conversation too, and a peer quoting an earlier
    // answer must not read as a fresh one.
    describe.each`
      scenario                            | replies
      ${'discussion precedes the answer'} | ${['What are the trade-offs?', 'Hard removal\n\n<!-- duo-answer: hard_removal -->']}
      ${'discussion follows the answer'}  | ${['Hard removal\n\n<!-- duo-answer: hard_removal -->', 'Agreed.']}
      ${'a peer quotes another option'}   | ${['Hard removal\n\n<!-- duo-answer: hard_removal -->', '> <!-- duo-answer: staged -->\n\nI prefer this.']}
    `('when $scenario', ({ replies }) => {
      beforeEach(() => {
        createComponent({ replies: asReplies(replies), isDiscussionResolved: true });
      });

      it('still shows the chosen option', () => {
        expect(answerText()).toBe('Hard removal');
      });
    });

    describe('when the thread carries more than one', () => {
      beforeEach(() => {
        createComponent({
          replies: asReplies([
            'Hard removal\n\n<!-- duo-answer: hard_removal -->',
            'Staged deprecation\n\n<!-- duo-answer: staged -->',
          ]),
          isDiscussionResolved: true,
        });
      });

      it('prefers the most recent answer', () => {
        expect(answerText()).toBe('Staged deprecation');
      });
    });

    it('does not resolve an already-resolved thread a second time', async () => {
      createComponent({ isDiscussionResolved: true });
      await chooseOption(0);

      expect(createNoteHandler).toHaveBeenCalled();
      expect(resolveHandler).not.toHaveBeenCalled();
    });
  });

  describe('when the user cannot resolve the thread', () => {
    const DRAFT_KEY = `autosave/${DISCUSSION_ID}-duo-answer`;

    it('posts the answer, leaves the thread open, and keeps the options on offer', async () => {
      createComponent({ isDiscussionResolvable: false });
      await chooseOption(0);

      expect(createNoteHandler).toHaveBeenCalledWith({
        input: {
          noteableId: WORK_ITEM_ID,
          discussionId: DISCUSSION_ID,
          body: 'Hard removal\n\n<!-- duo-answer: hard_removal -->',
          internal: false,
        },
      });
      expect(resolveHandler).not.toHaveBeenCalled();
      expect(findSingleSelect().exists()).toBe(true);
      expect(findAnswer().exists()).toBe(false);
    });

    it('drops the ticked options and the drafted answer, so nothing reads as accepted', async () => {
      localStorage.setItem(DRAFT_KEY, 'Neither option fits.');
      createComponent({ body: MULTI_QUESTION, isDiscussionResolvable: false });

      findMultiSelect().vm.$emit('input', ['sp_sso']);
      await nextTick();
      findSubmit().vm.$emit('click');
      await waitForPromises();

      expect(findMultiSelect().props('checkedIds')).toEqual([]);
      expect(localStorage.getItem(DRAFT_KEY)).toBe(null);
      expect(findAnswers()).toHaveLength(0);
    });

    it.each`
      scenario         | isDiscussionResolvable
      ${'a guest'}     | ${false}
      ${'anyone else'} | ${true}
    `(
      'shows an unresolved thread as unanswered to $scenario, whoever replied',
      ({ isDiscussionResolvable }) => {
        createComponent({
          replies: asReplies(['Hard removal\n\n<!-- duo-answer: hard_removal -->']),
          isDiscussionResolved: false,
          isDiscussionResolvable,
        });

        expect(findSingleSelect().exists()).toBe(true);
        expect(findAnswer().exists()).toBe(false);
      },
    );
  });

  describe('when the thread is resolved without an answer', () => {
    const findOptionRows = () => wrapper.findAllByTestId('duo-question-option');

    it.each`
      shape              | body
      ${'single select'} | ${CLOSED_QUESTION}
      ${'multi select'}  | ${MULTI_QUESTION}
    `('collapses $shape options behind a toggle and offers nothing to click', ({ body }) => {
      createComponent({ body, isDiscussionResolved: true });

      expect(findOptionsToggle().text()).toBe('Show suggested answers');
      expect(findCollapse().props('visible')).toBe(false);
      expect(findSingleSelect().props('disabled')).toBe(true);
      expect(findSubmit().exists()).toBe(false);
    });

    it.each`
      shape              | body
      ${'single select'} | ${CLOSED_QUESTION}
      ${'multi select'}  | ${MULTI_QUESTION}
    `('marks every $shape option as not chosen with rows, not checkboxes', ({ body }) => {
      createComponent({ body, isDiscussionResolved: true });

      expect(findMultiSelect().exists()).toBe(false);
      expect(findSingleSelect().props()).toMatchObject({ disabled: true, unchosen: true });
    });

    it.each`
      shape              | body
      ${'single select'} | ${CLOSED_QUESTION}
      ${'multi select'}  | ${MULTI_QUESTION}
    `('offers no typed answer on a $shape question', ({ body }) => {
      createComponent({ body, isDiscussionResolved: true });

      expect(findCustomAnswerInput().exists()).toBe(false);
    });

    it('reveals the options and flips the toggle on each click', async () => {
      createComponent({ isDiscussionResolved: true });
      await findOptionsToggle().vm.$emit('click');

      expect(findOptionsToggle().text()).toBe('Hide suggested answers');
      expect(findCollapse().props('visible')).toBe(true);

      await findOptionsToggle().vm.$emit('click');

      expect(findOptionsToggle().text()).toBe('Show suggested answers');
      expect(findCollapse().props('visible')).toBe(false);
    });

    it.each`
      shape              | body               | count
      ${'single select'} | ${CLOSED_QUESTION} | ${2}
      ${'multi select'}  | ${MULTI_QUESTION}  | ${3}
    `(
      'leaves the revealed $shape rows unfocusable, so the record cannot be answered',
      async ({ body, count }) => {
        createComponent({ body, isDiscussionResolved: true, mountFn: mountExtended });
        await findOptionsToggle().trigger('click');

        expect(findOptionRows()).toHaveLength(count);
        findOptionRows().wrappers.forEach((row) => {
          expect(row.attributes('disabled')).toBeDefined();
        });
      },
    );

    describe('when the thread is unresolved', () => {
      beforeEach(() => {
        createComponent();
      });

      it('offers no toggle', () => {
        expect(findOptionsToggle().exists()).toBe(false);
      });
    });
  });

  describe('when the thread is resolved with an answer', () => {
    const findOptionRows = () => wrapper.findAllByTestId('duo-question-option');
    const HARD_REMOVAL_REPLY = 'Hard removal\n\n<!-- duo-answer: hard_removal -->';

    it.each`
      scenario                | body               | reply                                                                               | find                | unchosenIds
      ${'picking one option'} | ${CLOSED_QUESTION} | ${HARD_REMOVAL_REPLY}                                                               | ${findSingleSelect} | ${['staged']}
      ${'typing an answer'}   | ${CLOSED_QUESTION} | ${'Neither fits.\n\n<!-- duo-answer: rejected -->'}                                 | ${findSingleSelect} | ${['hard_removal', 'staged']}
      ${'picking several'}    | ${MULTI_QUESTION}  | ${'- SP-initiated SSO\n- IdP-initiated SSO\n\n<!-- duo-answer: sp_sso,idp_sso -->'} | ${findSingleSelect} | ${['jit']}
    `(
      'collapses the options left unchosen after $scenario behind a toggle',
      ({ body, reply, find, unchosenIds }) => {
        createComponent({ body, replies: asReplies([reply]), isDiscussionResolved: true });

        expect(findOptionsToggle().text()).toBe('Show other suggested answers');
        expect(findCollapse().props('visible')).toBe(false);
        expect(
          find()
            .props('options')
            .map(({ id }) => id),
        ).toEqual(unchosenIds);
        expect(find().props('disabled')).toBe(true);
        expect(findCustomAnswerInput().exists()).toBe(false);
        expect(findSubmit().exists()).toBe(false);
      },
    );

    it('reveals the other options and flips the toggle on each click', async () => {
      createComponent({ replies: asReplies([HARD_REMOVAL_REPLY]), isDiscussionResolved: true });
      await findOptionsToggle().vm.$emit('click');

      expect(findOptionsToggle().text()).toBe('Hide other suggested answers');
      expect(findCollapse().props('visible')).toBe(true);
      expect(answerText()).toBe('Hard removal');

      await findOptionsToggle().vm.$emit('click');

      expect(findOptionsToggle().text()).toBe('Show other suggested answers');
      expect(findCollapse().props('visible')).toBe(false);
    });

    it('leaves the revealed rows unfocusable, so the record cannot be answered again', async () => {
      createComponent({
        replies: asReplies([HARD_REMOVAL_REPLY]),
        isDiscussionResolved: true,
        mountFn: mountExtended,
      });
      await findOptionsToggle().trigger('click');

      expect(findOptionRows()).toHaveLength(1);
      expect(findOptionRows().at(0).text()).toContain('Staged deprecation');
      expect(findOptionRows().at(0).attributes('disabled')).toBeDefined();
    });

    it('marks the multi-select options left unchosen with rows, not checkboxes', () => {
      createComponent({
        body: MULTI_QUESTION,
        replies: asReplies(['- SP-initiated SSO\n\n<!-- duo-answer: sp_sso -->']),
        isDiscussionResolved: true,
      });

      expect(findMultiSelect().exists()).toBe(false);
      expect(findSingleSelect().props()).toMatchObject({ disabled: true, unchosen: true });
      expect(
        findSingleSelect()
          .props('options')
          .map(({ id }) => id),
      ).toEqual(['jit', 'idp_sso']);
    });

    describe('when every option was chosen', () => {
      it('offers no toggle', () => {
        createComponent({
          body: MULTI_QUESTION,
          replies: asReplies(['- All\n\n<!-- duo-answer: sp_sso,jit,idp_sso -->']),
          isDiscussionResolved: true,
        });

        expect(findOptionsToggle().exists()).toBe(false);
        expect(findMultiSelect().exists()).toBe(false);
      });
    });

    it('collapses the other options once an answer given in this session resolves the thread', async () => {
      createComponent();
      await chooseOption(1);
      await wrapper.setProps({ isDiscussionResolved: true });

      expect(findOptionsToggle().text()).toBe('Show other suggested answers');
      expect(findCollapse().props('visible')).toBe(false);
      expect(
        findSingleSelect()
          .props('options')
          .map(({ id }) => id),
      ).toEqual(['hard_removal']);
    });
  });

  describe('when a resolved answer is changed', () => {
    const HARD_REMOVAL_REPLY = 'Hard removal\n\n<!-- duo-answer: hard_removal -->';
    const STAGED_REPLY = 'Staged deprecation\n\n<!-- duo-answer: staged -->';
    const MULTI_REPLY =
      '- SP-initiated SSO\n- Single logout (SLO)\n\n<!-- duo-answer: sp_sso,rejected -->';

    const createAnswered = (props = {}) =>
      createComponent({
        replies: asReplies([HARD_REMOVAL_REPLY]),
        isDiscussionResolved: true,
        ...props,
      });
    const startChanging = () => findChangeAnswer().vm.$emit('click');

    beforeEach(() => {
      window.gon = { current_user_id: CURRENT_USER_ID };
    });

    describe.each`
      scenario                                | props
      ${'the thread is unresolved'}           | ${{ isDiscussionResolved: false }}
      ${'the thread has no answer'}           | ${{ replies: [] }}
      ${'the user cannot reply'}              | ${{ canReply: false }}
      ${'the user cannot resolve the thread'} | ${{ isDiscussionResolvable: false }}
    `('when $scenario', ({ props }) => {
      beforeEach(() => createAnswered(props));

      it('offers no way to change the answer', () => {
        expect(findChangeAnswer().exists()).toBe(false);
      });
    });

    describe('when every option was chosen', () => {
      beforeEach(() =>
        createAnswered({
          body: MULTI_QUESTION,
          replies: asReplies(['- All\n\n<!-- duo-answer: sp_sso,jit,idp_sso -->']),
        }),
      );

      it('offers to change the answer', () => {
        expect(findChangeAnswer().text()).toBe('Change answer');
      });
    });

    describe('when changing is started', () => {
      beforeEach(async () => {
        createAnswered();
        await startChanging();
      });

      it('offers every option to pick from, without a typed answer', () => {
        expect(findAnswer().exists()).toBe(false);
        expect(findChangeAnswer().exists()).toBe(false);
        expect(findOptionsToggle().exists()).toBe(false);
        expect(findCollapse().props('visible')).toBe(true);
        expect(findSingleSelect().props()).toMatchObject({ disabled: false, unchosen: false });
        expect(
          findSingleSelect()
            .props('options')
            .map(({ id }) => id),
        ).toEqual(['hard_removal', 'staged']);
        expect(findCustomAnswerInput().exists()).toBe(false);
      });

      describe('when cancelled', () => {
        beforeEach(() => findCancelChange().vm.$emit('click'));

        it('goes back to the answer', () => {
          expect(answerText()).toBe('Hard removal');
          expect(findChangeAnswer().exists()).toBe(true);
        });
      });

      describe('when the same option is picked', () => {
        beforeEach(() => chooseOption(0));

        it('goes back to the answer without posting', () => {
          expect(createNoteHandler).not.toHaveBeenCalled();
          expect(answerText()).toBe('Hard removal');
        });
      });

      describe('when another option is picked', () => {
        beforeEach(() => chooseOption(1));

        it('posts it as a new reply and leaves the thread resolved', () => {
          expect(createNoteHandler).toHaveBeenCalledWith({
            input: {
              noteableId: WORK_ITEM_ID,
              discussionId: DISCUSSION_ID,
              body: STAGED_REPLY,
              internal: false,
            },
          });
          expect(resolveHandler).not.toHaveBeenCalled();
          expect(answerText()).toBe('Staged deprecation');
          expect(findChangeAnswer().exists()).toBe(true);
        });

        it('updates the decision instead of resolving it', () => {
          expect(resolveDuoQuestionDecision).not.toHaveBeenCalled();
          expect(updateDuoQuestionDecision).toHaveBeenCalledWith({
            apolloClient: expect.any(Object),
            fullPath: FULL_PATH,
            workItemIid: WORK_ITEM_IID,
            discussionId: DISCUSSION_ID,
            questionNote: expect.objectContaining({ id: NOTE_ID }),
            answerNote: {
              id: createWorkItemNoteResponse().data.createNote.note.id,
              body: STAGED_REPLY,
            },
            currentUserId: `gid://gitlab/User/${CURRENT_USER_ID}`,
          });
          expect(wrapper.emitted('duo-question-answered')).toEqual([[]]);
        });
      });

      describe('when posting fails', () => {
        beforeEach(async () => {
          createNoteHandler.mockRejectedValueOnce(new Error('nope'));
          await chooseOption(1);
        });

        it('keeps the options on offer', () => {
          expect(wrapper.emitted('error')).toHaveLength(1);
          expect(findSingleSelect().props('disabled')).toBe(false);
          expect(updateDuoQuestionDecision).not.toHaveBeenCalled();
        });
      });
    });

    describe('when changing is started from the page', () => {
      const findOptionRows = () => wrapper.findAllByTestId('duo-question-option');

      beforeEach(async () => {
        createAnswered({ mountFn: mountExtended, attachTo: document.body });
        await findChangeAnswer().trigger('click');
        await waitForPromises();
      });

      it('moves focus to the first option', () => {
        expect(document.activeElement).toBe(findOptionRows().at(0).element);
      });

      describe.each`
        scenario                      | act
        ${'cancelled'}                | ${() => findCancelChange().trigger('click')}
        ${'another option is picked'} | ${() => findOptionRows().at(1).trigger('click')}
      `('when $scenario', ({ act }) => {
        beforeEach(async () => {
          await act();
          await waitForPromises();
        });

        it('moves focus back to the change answer action', () => {
          expect(document.activeElement).toBe(findChangeAnswer().element);
        });
      });
    });

    describe('when only offered options were picked on a multi-select question', () => {
      beforeEach(async () => {
        createAnswered({
          body: MULTI_QUESTION,
          replies: asReplies(['- SP-initiated SSO\n\n<!-- duo-answer: sp_sso -->']),
        });
        await startChanging();
      });

      it('keeps submit disabled', () => {
        expect(findSubmit().props('disabled')).toBe(true);
      });

      describe('when the picks change', () => {
        beforeEach(() => findMultiSelect().vm.$emit('input', ['sp_sso', 'jit']));

        it('enables submit', () => {
          expect(findSubmit().props('disabled')).toBe(false);
        });
      });
    });

    describe('when the question accepts several answers', () => {
      beforeEach(async () => {
        createAnswered({ body: MULTI_QUESTION, replies: asReplies([MULTI_REPLY]) });
        await startChanging();
      });

      it('ticks the offered options already chosen and drops the typed one', () => {
        expect(findMultiSelect().props('checkedIds')).toEqual(['sp_sso']);
        expect(findCustomAnswerInput().exists()).toBe(false);
      });

      // Dropping the typed answer is itself a change.
      it('allows submitting the offered picks alone', () => {
        expect(findSubmit().props('disabled')).toBe(false);
      });

      describe('when the changed picks are submitted', () => {
        beforeEach(async () => {
          await findMultiSelect().vm.$emit('input', ['jit']);
          findSubmit().vm.$emit('click');
          await waitForPromises();
        });

        it('posts them and lists them as the answer', () => {
          expect(createNoteHandler).toHaveBeenCalledWith({
            input: expect.objectContaining({
              body: '- Just-in-time provisioning\n\n<!-- duo-answer: jit -->',
            }),
          });
          expect(findAnswers().wrappers.map((w) => w.text())).toEqual([
            'Just-in-time provisioning',
          ]);
          expect(updateDuoQuestionDecision).toHaveBeenCalled();
        });
      });
    });
  });

  describe('when the user cannot reply', () => {
    it.each`
      shape              | body               | find
      ${'single select'} | ${CLOSED_QUESTION} | ${findSingleSelect}
      ${'multi select'}  | ${MULTI_QUESTION}  | ${findMultiSelect}
    `('shows $shape options but offers nothing to click', ({ body, find }) => {
      createComponent({ body, canReply: false });

      expect(find().props('disabled')).toBe(true);
      expect(findCustomAnswerInput().exists()).toBe(false);
      expect(findSubmit().exists()).toBe(false);
    });

    it('still shows the answer a resolved thread carries', () => {
      createComponent({
        replies: asReplies(['Hard removal\n\n<!-- duo-answer: hard_removal -->']),
        isDiscussionResolved: true,
        canReply: false,
      });

      expect(answerText()).toBe('Hard removal');
    });
  });

  describe('when an answer settles the question', () => {
    beforeEach(async () => {
      createComponent();
      await chooseOption(1);
    });

    it('emits duo-question-answered once the thread is resolved', () => {
      expect(resolveHandler).toHaveBeenCalled();
      expect(wrapper.emitted('duo-question-answered')).toEqual([[]]);
    });
  });

  describe('when an answer does not settle the question', () => {
    describe.each`
      scenario                                | isDiscussionResolvable | postFails
      ${'posting the answer fails'}           | ${true}                | ${true}
      ${'the user cannot resolve the thread'} | ${false}               | ${false}
    `('when $scenario', ({ isDiscussionResolvable, postFails }) => {
      beforeEach(async () => {
        createComponent({ isDiscussionResolvable });
        if (postFails) createNoteHandler.mockRejectedValueOnce(new Error('nope'));
        await chooseOption(1);
      });

      it('does not emit duo-question-answered', () => {
        expect(wrapper.emitted('duo-question-answered')).toBeUndefined();
      });
    });
  });

  describe('when the answer posts but the thread will not resolve', () => {
    beforeEach(async () => {
      createComponent();
      resolveHandler.mockRejectedValueOnce(new Error('nope'));
      await chooseOption(0);
    });

    it('keeps the answer and reports the thread, not the answer, as the failure', () => {
      expect(answerText()).toBe('Hard removal');
      expect(wrapper.emitted('error')).toEqual([
        [
          'Your answer was posted, but the thread could not be resolved. Resolve it manually so GitLab Duo can continue.',
        ],
      ]);
    });
  });

  describe('when posting the answer fails', () => {
    describe.each`
      scenario                        | fail
      ${'the request rejects'}        | ${(handler) => handler.mockRejectedValueOnce(new Error('nope'))}
      ${'the payload carries errors'} | ${(handler) => handler.mockResolvedValueOnce(createWorkItemNoteResponse({ errors: ['Note cannot be created'] }))}
    `('and $scenario', ({ fail }) => {
      beforeEach(async () => {
        createComponent();
        fail(createNoteHandler);
        await chooseOption(0);
      });

      it('leaves the question answerable', () => {
        expect(wrapper.emitted('error')).toHaveLength(1);
        expect(findSingleSelect().exists()).toBe(true);
        expect(findAnswer().exists()).toBe(false);
        // No reply was posted, so resolving would settle a question nobody answered.
        expect(resolveHandler).not.toHaveBeenCalled();
      });
    });
  });

  describe('description update', () => {
    const MINUTE_IN_MS = 60 * 1000;
    const ANSWER_REPLY = 'Hard removal\n\n<!-- duo-answer: hard_removal -->';
    const DESCRIPTION_VERSION = {
      __typename: 'DescriptionVersion',
      id: 'gid://gitlab/DescriptionVersion/9',
    };
    const minutesAgo = (minutes) => new Date(Date.now() - minutes * MINUTE_IN_MS).toISOString();
    const SYSTEM_NOTE_ID = 'gid://gitlab/Note/2428';
    const getVersionNoteCreated = (createdAt) => (versionId) =>
      versionId === DESCRIPTION_VERSION.id ? { id: SYSTEM_NOTE_ID, createdAt } : null;
    const buildQuestionDecision = (overrides = {}) =>
      buildMockDecision({
        discussionId: DISCUSSION_ID,
        resolvedAt: minutesAgo(0),
        descriptionVersion: null,
        ...overrides,
      });
    const createAnsweredComponent = (options = {}) => {
      createComponent({
        replies: asReplies([ANSWER_REPLY]),
        isDiscussionResolved: true,
        decisions: [buildQuestionDecision()],
        ...options,
      });
      return waitForPromises();
    };
    const pushDescriptionUpdate = () =>
      subscription.next({
        data: { issuableDescriptionUpdated: { __typename: 'WorkItem', id: WORK_ITEM_ID } },
      });

    describe('when the question is not answered yet', () => {
      beforeEach(() => createComponent());

      it('renders the live region before there is a status to announce', () => {
        expect(findDescriptionStatus().attributes('role')).toBe('status');
        expect(findDescriptionUpdate().exists()).toBe(false);
      });
    });

    describe('when the answered decision is waiting for its description version', () => {
      beforeEach(() => createAnsweredComponent());

      it('shows that the description is being updated', () => {
        expect(findDescriptionUpdate().exists()).toBe(true);
      });

      it('shows the status inside the live region', () => {
        expect(findDescriptionStatus().attributes('role')).toBe('status');
        expect(findDescriptionStatus().classes()).not.toContain('gl-sr-only');
        expect(findDescriptionStatus().findComponent(DuoQuestionDescriptionUpdate).exists()).toBe(
          true,
        );
      });

      it('shows the status after the answer actions', () => {
        const position = findChangeAnswer().element.compareDocumentPosition(
          findDescriptionUpdate().element,
        );

        expect(position).toBe(Node.DOCUMENT_POSITION_FOLLOWING);
      });

      it('fetches the decisions of the work item', () => {
        expect(decisionLogHandler).toHaveBeenCalledWith({
          fullPath: FULL_PATH,
          iid: WORK_ITEM_IID,
        });
      });

      it('subscribes to description updates of the work item', () => {
        expect(subscriptionHandler).toHaveBeenCalledWith({ issuableId: WORK_ITEM_ID });
      });

      it('fetches the decision again without waiting for a signal', async () => {
        decisionLogHandler.mockResolvedValue(
          decisionLogResponse([buildQuestionDecision({ descriptionVersion: DESCRIPTION_VERSION })]),
        );
        jest.advanceTimersByTime(1000);
        await waitForPromises();

        expect(decisionLogHandler).toHaveBeenCalledTimes(2);
        expect(findDescriptionUpdate().exists()).toBe(false);
      });

      it('stops showing the status once the update times out', async () => {
        jest.advanceTimersByTime(3 * MINUTE_IN_MS);
        await waitForPromises();

        expect(findDescriptionUpdate().exists()).toBe(false);
        expect(findDescriptionUpdated().exists()).toBe(false);
      });
    });

    describe('when the decision is fetched again', () => {
      const seedFragment = gql`
        fragment WorkItemDescriptionSeed on WorkItem {
          id
          features {
            description {
              description
            }
          }
        }
      `;
      let cache;

      beforeEach(async () => {
        await createAnsweredComponent({
          cacheOptions: { typePolicies: issuableClientConfig.cacheConfig.typePolicies },
        });
        cache = mockApollo.defaultClient.cache;
        cache.writeFragment({
          fragment: seedFragment,
          data: {
            __typename: 'WorkItem',
            id: mockWorkItemId,
            features: {
              __typename: 'WorkItemFeatures',
              description: { __typename: 'WorkItemWidgetDescription', description: 'Seeded.' },
            },
          },
        });
        pushDescriptionUpdate();
        await waitForPromises();
        jest.advanceTimersByTime(1000);
        await waitForPromises();
      });

      it('keeps the widgets other queries cached on the work item', () => {
        expect(decisionLogHandler).toHaveBeenCalledTimes(2);
        expect(
          cache.readFragment({
            id: cache.identify({ __typename: 'WorkItem', id: mockWorkItemId }),
            fragment: seedFragment,
          }).features.description.description,
        ).toBe('Seeded.');
      });
    });

    describe('when the description is updated', () => {
      beforeEach(async () => {
        await createAnsweredComponent();
        decisionLogHandler.mockResolvedValue(
          decisionLogResponse([buildQuestionDecision({ descriptionVersion: DESCRIPTION_VERSION })]),
        );
        pushDescriptionUpdate();
        await waitForPromises();
      });

      it('waits for the version to be linked before fetching the decision again', async () => {
        expect(decisionLogHandler).toHaveBeenCalledTimes(1);

        jest.advanceTimersByTime(1000);
        await waitForPromises();

        expect(decisionLogHandler).toHaveBeenCalledTimes(2);
      });

      it('does not fetch the decision again once unmounted', async () => {
        wrapper.unmount();
        jest.advanceTimersByTime(1000);
        await waitForPromises();

        expect(decisionLogHandler).toHaveBeenCalledTimes(1);
      });

      it('stops showing the status once the decision has its version', async () => {
        jest.advanceTimersByTime(1000);
        await waitForPromises();

        expect(findDescriptionUpdate().exists()).toBe(false);
      });

      it('announces in the live region that the description changed', async () => {
        jest.advanceTimersByTime(1000);
        await waitForPromises();

        expect(findDescriptionStatus().classes()).toContain('gl-sr-only');
        expect(findDescriptionUpdated().text()).toBe(
          'GitLab Duo changed the description to reflect this decision',
        );
      });
    });

    describe('when the version is not linked yet on the first refetch', () => {
      beforeEach(async () => {
        await createAnsweredComponent();
        pushDescriptionUpdate();
        jest.advanceTimersByTime(1000);
        await waitForPromises();
        decisionLogHandler.mockResolvedValue(
          decisionLogResponse([buildQuestionDecision({ descriptionVersion: DESCRIPTION_VERSION })]),
        );
      });

      it('keeps showing the status', () => {
        expect(findDescriptionUpdate().exists()).toBe(true);
      });

      it('fetches the decision again after a longer delay', async () => {
        jest.advanceTimersByTime(2000);
        await waitForPromises();

        expect(decisionLogHandler).toHaveBeenCalledTimes(3);
        expect(findDescriptionUpdate().exists()).toBe(false);
      });
    });

    describe('when a refetch is in flight', () => {
      let resolveRefetch;
      let rejectRefetch;

      beforeEach(async () => {
        await createAnsweredComponent();
        decisionLogHandler.mockImplementation(
          () =>
            new Promise((resolve, reject) => {
              resolveRefetch = () => resolve(decisionLogResponse([buildQuestionDecision()]));
              rejectRefetch = () => reject(new Error('Observable cancelled prematurely'));
            }),
        );
        pushDescriptionUpdate();
        jest.advanceTimersByTime(1000);
        await waitForPromises();
      });

      it('schedules no further refetch once unmounted', async () => {
        wrapper.unmount();
        resolveRefetch();
        await waitForPromises();

        expect(setTimeout).not.toHaveBeenCalledWith(expect.any(Function), 2000);
      });

      it('does not report a refetch that fails once unmounted', async () => {
        jest.spyOn(Sentry, 'captureException');
        wrapper.unmount();
        rejectRefetch();
        await waitForPromises();

        expect(Sentry.captureException).not.toHaveBeenCalled();
      });

      it('reports a refetch that fails while the card waits', async () => {
        jest.spyOn(Sentry, 'captureException');
        rejectRefetch();
        await waitForPromises();

        expect(Sentry.captureException).toHaveBeenCalledWith(expect.any(Error));
      });

      describe('when another update arrives', () => {
        beforeEach(async () => {
          pushDescriptionUpdate();
          resolveRefetch();
          await waitForPromises();
          jest.advanceTimersByTime(1000);
          await waitForPromises();
        });

        it('restarts the retries from the first delay', () => {
          expect(decisionLogHandler).toHaveBeenCalledTimes(3);
        });
      });
    });

    describe('when the version is never linked', () => {
      beforeEach(async () => {
        await createAnsweredComponent();
        pushDescriptionUpdate();
        for (const delay of [1000, 2000, 4000, 8000, 16000]) {
          jest.advanceTimersByTime(delay);
          // eslint-disable-next-line no-await-in-loop
          await waitForPromises();
        }
      });

      it('stops fetching the decision after four attempts', () => {
        expect(decisionLogHandler).toHaveBeenCalledTimes(5);
      });
    });

    describe('when the question is answered in this session and has no decision', () => {
      beforeEach(async () => {
        createComponent({ decisions: [] });
        await chooseOption(0);
        await wrapper.setProps({
          isDiscussionResolved: true,
          replies: asReplies([ANSWER_REPLY]),
        });
        await waitForPromises();
      });

      it('fetches the decision', () => {
        expect(decisionLogHandler).toHaveBeenCalledTimes(1);
      });

      it('does not subscribe to description updates', () => {
        expect(subscriptionHandler).not.toHaveBeenCalled();
      });
    });

    describe('when the decision has its description version', () => {
      beforeEach(() =>
        createAnsweredComponent({
          replies: [{ body: ANSWER_REPLY, createdAt: minutesAgo(5) }],
          decisions: [buildQuestionDecision({ descriptionVersion: DESCRIPTION_VERSION })],
          getDescriptionVersionNote: getVersionNoteCreated(minutesAgo(4)),
        }),
      );

      it('shows the description changes from the system note of that version', () => {
        expect(findDescriptionDiff().props('noteId')).toBe(SYSTEM_NOTE_ID);
        expect(findDescriptionUpdate().exists()).toBe(false);
      });

      it('does not announce a change that was made before the page loaded', () => {
        expect(findDescriptionUpdated().exists()).toBe(false);
      });

      it('shows the description changes outside the live region, so expanding them is not read out', () => {
        expect(findDescriptionStatus().findComponent(DuoQuestionDescriptionDiff).exists()).toBe(
          false,
        );
      });

      it('passes on an error from the description changes', () => {
        findDescriptionDiff().vm.$emit('error', 'Something went wrong');

        expect(wrapper.emitted('error')).toEqual([['Something went wrong']]);
      });
    });

    describe('when no system note is loaded for the description version', () => {
      beforeEach(() =>
        createAnsweredComponent({
          decisions: [buildQuestionDecision({ descriptionVersion: DESCRIPTION_VERSION })],
          getDescriptionVersionNote: () => null,
        }),
      );

      it('does not show the description changes', () => {
        expect(findDescriptionDiff().exists()).toBe(false);
      });
    });

    describe('when the answer was changed after the description version', () => {
      beforeEach(() =>
        createAnsweredComponent({
          replies: [
            { body: 'Staged deprecation\n\n<!-- duo-answer: staged -->', createdAt: minutesAgo(5) },
            { body: ANSWER_REPLY, createdAt: minutesAgo(1) },
          ],
          decisions: [buildQuestionDecision({ descriptionVersion: DESCRIPTION_VERSION })],
          getDescriptionVersionNote: getVersionNoteCreated(minutesAgo(4)),
        }),
      );

      it('does not show the description changes of the earlier answer', () => {
        expect(findDescriptionDiff().exists()).toBe(false);
      });
    });

    describe.each`
      scenario                                      | options
      ${'the thread is not resolved'}               | ${{ isDiscussionResolved: false }}
      ${'the thread is resolved without an answer'} | ${{ replies: [] }}
      ${'the thread is internal'}                   | ${{ internal: true }}
    `('when $scenario', ({ options }) => {
      beforeEach(() => createAnsweredComponent(options));

      it('does not fetch the decision', () => {
        expect(decisionLogHandler).not.toHaveBeenCalled();
      });

      it('shows no status', () => {
        expect(findDescriptionUpdate().exists()).toBe(false);
      });
    });

    describe.each`
      scenario                                         | decision
      ${'already has its description version'}         | ${{ descriptionVersion: DESCRIPTION_VERSION }}
      ${'is not resolved yet'}                         | ${{ resolvedAt: null }}
      ${'was resolved before the update timeout'}      | ${{ resolvedAt: minutesAgo(3) }}
      ${'was resolved without an answer'}              | ${{ options: { __typename: 'WorkItemDecisionOptionConnection', nodes: [] } }}
      ${'was recorded with `/decision` in the thread'} | ${{ question: null }}
      ${'belongs to another thread'}                   | ${{ discussionId: 'gid://gitlab/Discussion/other' }}
    `('when the decision $scenario', ({ decision }) => {
      beforeEach(() => createAnsweredComponent({ decisions: [buildQuestionDecision(decision)] }));

      it('shows no status', () => {
        expect(findDescriptionUpdate().exists()).toBe(false);
      });

      it('does not subscribe to description updates', () => {
        expect(subscriptionHandler).not.toHaveBeenCalled();
      });
    });
  });
});
