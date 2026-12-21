import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import ResolveWithDecisionButton from 'ee/work_items/components/notes/resolve_with_decision_button.vue';
import DecisionLogFormModal from 'ee/work_items/components/decision_log/decision_log_form_modal.vue';
import createDecisionMutation from 'ee/work_items/components/decision_log/graphql/create_decision.mutation.graphql';
import workItemParticipantsQuery from '~/work_items/graphql/work_item_participants.query.graphql';
import toast from '~/vue_shared/plugins/global_toast';
import {
  buildMockDecision,
  mockFullPath,
  mockWorkItemId,
  mockWorkItemIid,
} from '../decision_log/mock_data';

jest.mock('~/vue_shared/plugins/global_toast');

Vue.use(VueApollo);

const discussionId = 'gid://gitlab/Discussion/abc123';
const threadUrl = 'https://gitlab.example.com/acme/web/-/work_items/7#note_1';
const fields = {
  title: 'Use REST',
  resolvedBy: { id: 'gid://gitlab/User/1' },
  description: 'Two options were on the table.',
  resolutionRationale: '',
  sourceLink: threadUrl,
  discussionId,
};
const participants = [
  {
    __typename: 'UserCore',
    id: 'gid://gitlab/User/2',
    name: 'Jordan Lee',
    username: 'jordan.lee',
    avatarUrl: '/avatar.png',
    webUrl: '/jordan.lee',
    webPath: '/jordan.lee',
  },
];

const participantsResponse = () => ({
  data: {
    namespace: {
      __typename: 'Group',
      id: 'gid://gitlab/Group/1',
      workItem: {
        __typename: 'WorkItem',
        id: mockWorkItemId,
        features: {
          __typename: 'WorkItemFeatures',
          participants: {
            __typename: 'WorkItemWidgetParticipants',
            type: 'PARTICIPANTS',
            participants: { __typename: 'UserCoreConnection', count: 1, nodes: participants },
          },
        },
      },
    },
  },
});

const createSuccess = () => ({
  data: { workItemDecisionCreate: { decision: buildMockDecision(), errors: [] } },
});

describe('ResolveWithDecisionButton', () => {
  let wrapper;
  let createHandler;
  let participantsHandler;

  const createComponent = ({ handler = jest.fn().mockResolvedValue(createSuccess()) } = {}) => {
    createHandler = handler;
    participantsHandler = jest.fn().mockResolvedValue(participantsResponse());

    wrapper = shallowMountExtended(ResolveWithDecisionButton, {
      apolloProvider: createMockApollo([
        [createDecisionMutation, createHandler],
        [workItemParticipantsQuery, participantsHandler],
      ]),
      propsData: {
        workItemId: mockWorkItemId,
        fullPath: mockFullPath,
        workItemIid: mockWorkItemIid,
        discussionId,
        threadUrl,
      },
      slots: {
        default: '<button data-testid="resolve-thread-slot">Resolve thread</button>',
      },
    });
  };

  const findDropdown = () => wrapper.findComponentByTestId('resolve-options-dropdown');
  const findResolveWithDecisionItem = () => findDropdown().props('items')[0];
  const findFormModal = () => wrapper.findComponent(DecisionLogFormModal);
  const openForm = async () => {
    findResolveWithDecisionItem().action();
    await nextTick();
  };
  const saveForm = async () => {
    findFormModal().vm.$emit('save', fields);
    await waitForPromises();
  };

  describe('when mounted', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows the Resolve thread button', () => {
      expect(wrapper.findByTestId('resolve-thread-slot').exists()).toBe(true);
    });

    it('offers Resolve with decision in the dropdown', () => {
      expect(findDropdown().props('toggleText')).toBe('More resolve options');
      expect(findResolveWithDecisionItem().text).toBe('Resolve with decision');
    });

    it('does not show the form', () => {
      expect(findFormModal().exists()).toBe(false);
    });

    it('does not load the participants', () => {
      expect(participantsHandler).not.toHaveBeenCalled();
    });

    describe('when Resolve with decision is selected', () => {
      beforeEach(() => openForm());

      it('opens the form for the thread', () => {
        expect(findFormModal().props()).toMatchObject({
          visible: true,
          fullPath: mockFullPath,
          discussionId,
          threadUrl,
        });
      });

      it('loads the participants of this work item', () => {
        expect(participantsHandler).toHaveBeenCalledWith({
          fullPath: mockFullPath,
          iid: mockWorkItemIid,
        });
      });

      describe('when the participants load', () => {
        beforeEach(() => waitForPromises());

        it('lists them in the form', () => {
          expect(findFormModal().props('participants')).toEqual(participants);
        });
      });

      describe('when the form saves', () => {
        beforeEach(() => saveForm());

        it('records the decision for the thread', () => {
          expect(createHandler).toHaveBeenCalledWith({
            input: expect.objectContaining({ workItemId: mockWorkItemId, discussionId }),
          });
        });

        it('confirms the decision was created', () => {
          expect(toast).toHaveBeenCalledWith('Decision created.');
        });

        it('closes the form', () => {
          expect(findFormModal().exists()).toBe(false);
        });

        it('asks to resolve the thread', () => {
          expect(wrapper.emitted('resolve')).toHaveLength(1);
        });
      });
    });
  });

  describe('when the decision cannot be created', () => {
    beforeEach(async () => {
      createComponent({
        handler: jest.fn().mockResolvedValue({
          data: { workItemDecisionCreate: { decision: null, errors: ['Too long'] } },
        }),
      });
      await openForm();
      await saveForm();
    });

    it('shows the error in the form', () => {
      expect(findFormModal().props('errorMessage')).toBe('Too long');
    });

    it('does not ask to resolve the thread', () => {
      expect(wrapper.emitted('resolve')).toBeUndefined();
    });
  });
});
