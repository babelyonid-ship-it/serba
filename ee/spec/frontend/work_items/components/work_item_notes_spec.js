import { GlModal } from '@gitlab/ui';
import { cloneDeep } from 'lodash-es';
import { shallowMount } from '@vue/test-utils';
import Vue from 'vue';
import gql from 'graphql-tag';
import VueApollo from 'vue-apollo';
import { useLocalStorageSpy } from 'helpers/local_storage_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import { config as issuableClientConfig } from '~/graphql_shared/issuable_default_client';
import SystemNote from '~/work_items/components/notes/system_note.vue';
import WorkItemNotes from '~/work_items/components/work_item_notes.vue';
import workItemNotesByIidQuery from '~/work_items/graphql/notes/work_item_notes_by_iid.query.graphql';
import deleteWorkItemNoteMutation from '~/work_items/graphql/notes/delete_work_item_notes.mutation.graphql';
import workItemNoteCreatedSubscription from '~/work_items/graphql/notes/work_item_note_created.subscription.graphql';
import workItemNoteUpdatedSubscription from '~/work_items/graphql/notes/work_item_note_updated.subscription.graphql';
import workItemNoteDeletedSubscription from '~/work_items/graphql/notes/work_item_note_deleted.subscription.graphql';
import decisionLogQuery from 'ee/work_items/components/decision_log/graphql/decision_log.query.graphql';
import { WORK_ITEM_NOTES_SORT_ORDER_KEY } from '~/work_items/constants';
import { DESC } from '~/notes/constants';
import {
  mockWorkItemNotesByIidResponse,
  workItemNotesCreateSubscriptionResponse,
  workItemNotesUpdateSubscriptionResponse,
  workItemNotesDeleteSubscriptionResponse,
  workItemNotesWithSystemNotesWithChangedDescription,
  workItemQueryResponse,
} from '../mock_data';
import {
  buildMockDecision,
  decisionLogResponse,
  mockWorkItemId as decisionLogWorkItemId,
} from './decision_log/mock_data';

const mockWorkItemId = workItemQueryResponse.data.workItem.id;
const mockWorkItemIid = workItemQueryResponse.data.workItem.iid;

describe('WorkItemNotes component', () => {
  let wrapper;
  let mockApollo;

  Vue.use(VueApollo);

  const showModal = jest.fn();

  const findAllSystemNotes = () => wrapper.findAllComponents(SystemNote);

  const notesWithChangedDescriptionResponse = workItemNotesWithSystemNotesWithChangedDescription;

  const workItemNotesQueryHandler = jest.fn().mockResolvedValue(mockWorkItemNotesByIidResponse);

  const workItemNotesWithChangedDescriptionHandler = jest
    .fn()
    .mockResolvedValue(notesWithChangedDescriptionResponse);
  const deleteWorkItemNoteMutationSuccessHandler = jest.fn().mockResolvedValue({
    data: { destroyNote: { note: null, __typename: 'DestroyNote' } },
  });
  const notesCreateSubscriptionHandler = jest
    .fn()
    .mockResolvedValue(workItemNotesCreateSubscriptionResponse);
  const notesUpdateSubscriptionHandler = jest
    .fn()
    .mockResolvedValue(workItemNotesUpdateSubscriptionResponse);
  const notesDeleteSubscriptionHandler = jest
    .fn()
    .mockResolvedValue(workItemNotesDeleteSubscriptionResponse);

  const createComponent = ({
    workItemId = mockWorkItemId,
    workItemIid = mockWorkItemIid,
    defaultWorkItemNotesQueryHandler = workItemNotesQueryHandler,
    deleteWINoteMutationHandler = deleteWorkItemNoteMutationSuccessHandler,
    decisionLogHandler = jest.fn().mockResolvedValue(decisionLogResponse([])),
    glFeatures = {},
    cacheOptions,
  } = {}) => {
    mockApollo = createMockApollo(
      [
        [workItemNotesByIidQuery, defaultWorkItemNotesQueryHandler],
        [deleteWorkItemNoteMutation, deleteWINoteMutationHandler],
        [workItemNoteCreatedSubscription, notesCreateSubscriptionHandler],
        [workItemNoteUpdatedSubscription, notesUpdateSubscriptionHandler],
        [workItemNoteDeletedSubscription, notesDeleteSubscriptionHandler],
        [decisionLogQuery, decisionLogHandler],
      ],
      {},
      cacheOptions,
    );
    wrapper = shallowMount(WorkItemNotes, {
      apolloProvider: mockApollo,
      provide: {
        isGroup: false,
        glFeatures,
      },
      propsData: {
        fullPath: 'test-path',
        uploadsPath: '/group/project/uploads',
        workItemId,
        workItemIid,
        workItemType: 'task',
      },
      stubs: {
        GlModal: stubComponent(GlModal, { methods: { show: showModal } }),
      },
    });
  };

  describe('system notes with description changes', () => {
    it('collapses notes with time difference of 10 mins into one', async () => {
      const {
        discussions: { nodes },
      } = notesWithChangedDescriptionResponse.data.namespace.workItem.features.notes;

      createComponent({
        defaultWorkItemNotesQueryHandler: workItemNotesWithChangedDescriptionHandler,
      });

      await waitForPromises();

      expect(findAllSystemNotes()).not.toHaveLength(nodes.length);
      expect(findAllSystemNotes()).toHaveLength(2);
    });

    describe('when a decision saved one of the merged changes', () => {
      let decisionLogHandler;

      beforeEach(() => {
        decisionLogHandler = jest.fn().mockResolvedValue(
          decisionLogResponse([
            buildMockDecision({
              descriptionVersion: {
                __typename: 'DescriptionVersion',
                id: 'gid://gitlab/DescriptionVersion/199',
              },
            }),
          ]),
        );
      });

      describe('and the decision log is enabled', () => {
        beforeEach(async () => {
          createComponent({
            defaultWorkItemNotesQueryHandler: workItemNotesWithChangedDescriptionHandler,
            decisionLogHandler,
            glFeatures: { decisionLog: true },
          });
          await waitForPromises();
        });

        it('keeps the change of the decision apart', () => {
          expect(findAllSystemNotes()).toHaveLength(3);
        });
      });

      describe('and the decision log is disabled', () => {
        beforeEach(async () => {
          createComponent({
            defaultWorkItemNotesQueryHandler: workItemNotesWithChangedDescriptionHandler,
            decisionLogHandler,
            glFeatures: { decisionLog: false },
          });
          await waitForPromises();
        });

        it('does not fetch the decision log', () => {
          expect(decisionLogHandler).not.toHaveBeenCalled();
          expect(findAllSystemNotes()).toHaveLength(2);
        });
      });
    });

    describe('when the decision log is fetched again', () => {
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
        createComponent({
          glFeatures: { decisionLog: true },
          // Only the `features` merge, as the full set loops on these notes mocks.
          cacheOptions: {
            typePolicies: { WorkItem: issuableClientConfig.cacheConfig.typePolicies.WorkItem },
          },
        });
        await waitForPromises();
        cache = mockApollo.defaultClient.cache;
        cache.writeFragment({
          fragment: seedFragment,
          data: {
            __typename: 'WorkItem',
            id: decisionLogWorkItemId,
            features: {
              __typename: 'WorkItemFeatures',
              description: { __typename: 'WorkItemWidgetDescription', description: 'Seeded.' },
            },
          },
        });
        // As the `/decision` quick action does.
        await mockApollo.defaultClient.refetchQueries({ include: [decisionLogQuery] });
      });

      it('keeps the widgets other queries cached on the work item', () => {
        expect(
          cache.readFragment({
            id: cache.identify({ __typename: 'WorkItem', id: decisionLogWorkItemId }),
            fragment: seedFragment,
          }).features.description.description,
        ).toBe('Seeded.');
      });
    });

    describe('when notes are fetched in descending order', () => {
      useLocalStorageSpy();

      it('collapses notes with time difference of 10 mins into one', async () => {
        localStorage.setItem(WORK_ITEM_NOTES_SORT_ORDER_KEY, DESC);

        const reversedNotes = cloneDeep(notesWithChangedDescriptionResponse);
        const discussions = reversedNotes.data.namespace.workItem.features.notes.discussions.nodes;

        discussions.reverse();

        createComponent({
          defaultWorkItemNotesQueryHandler: jest.fn().mockResolvedValue(reversedNotes),
        });

        await waitForPromises();

        expect(findAllSystemNotes()).not.toHaveLength(discussions.length);
        expect(findAllSystemNotes()).toHaveLength(2);
      });
    });
  });
});
