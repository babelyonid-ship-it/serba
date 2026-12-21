import { GlAvatarLink, GlSprintf } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import HiddenBadge from '~/issuable/components/hidden_badge.vue';
import LockedBadge from '~/issuable/components/locked_badge.vue';
import WorkItemCreatedUpdated from '~/work_items/components/work_item_created_updated.vue';
import ConfidentialityBadge from '~/vue_shared/components/confidentiality_badge.vue';
import ImportedBadge from '~/vue_shared/components/imported_badge.vue';
import WorkItemTypeIcon from '~/work_items/components/work_item_type_icon.vue';
import WorkItemStateBadge from '~/work_items/components/work_item_state_badge.vue';
import workItemByIidQuery from '~/work_items/graphql/work_item_by_iid.query.graphql';
import { workItemByIidResponseFactory, mockAssignees } from 'ee_else_ce_jest/work_items/mock_data';

describe('work-item-createdUpdated component', () => {
  let wrapper;
  let successHandler;

  Vue.use(VueApollo);

  const findCreatedAt = () => wrapper.find('[data-testid="work-item-created"]');

  const findCreatedAtText = () => findCreatedAt().text().replace(/\s+/g, ' ');
  const findAuthorLink = () => wrapper.find('[data-testid="work-item-author"]');
  const findWorkItemTypeIcon = () => wrapper.findComponent(WorkItemTypeIcon);
  const findConfidentialityBadge = () => wrapper.findComponent(ConfidentialityBadge);
  const findHiddenBadge = () => wrapper.findComponent(HiddenBadge);
  const findImportedBadge = () => wrapper.findComponent(ImportedBadge);
  const findLockedBadge = () => wrapper.findComponent(LockedBadge);
  const findWorkItemStateBadge = () => wrapper.findComponent(WorkItemStateBadge);

  const createComponent = async ({
    workItemIid = '1',
    author = null,
    externalAuthor = null,
    hidden = false,
    imported = false,
    updatedAt,
    confidential = false,
    discussionLocked = false,
    updateInProgress = false,
    movedToWorkItemUrl = null,
    duplicatedToWorkItemUrl = null,
    features = null,
    namespaceId = null,
  } = {}) => {
    const workItemQueryResponse = workItemByIidResponseFactory({
      author,
      externalAuthor,
      hidden,
      imported,
      updatedAt,
      confidential,
      discussionLocked,
      movedToWorkItemUrl,
      duplicatedToWorkItemUrl,
      features,
    });
    if (namespaceId) {
      workItemQueryResponse.data.namespace.workItem.namespace.id = namespaceId;
    }

    successHandler = jest.fn().mockResolvedValue(workItemQueryResponse);

    wrapper = shallowMount(WorkItemCreatedUpdated, {
      apolloProvider: createMockApollo([[workItemByIidQuery, successHandler]]),
      propsData: {
        fullPath: '/some/project',
        workItemIid,
        updateInProgress,
      },
      stubs: {
        GlAvatarLink,
        GlSprintf,
      },
    });

    await waitForPromises();
  };

  describe('when the query is completed', () => {
    beforeEach(async () => {
      await createComponent();
    });

    it('calls the successHandler', () => {
      expect(successHandler).toHaveBeenCalled();
      expect(findCreatedAt().exists()).toBe(true);
    });
  });

  it('renders nothing while the query is still loading', () => {
    createComponent();

    expect(wrapper.element.nodeType).toBe(Node.COMMENT_NODE);
  });

  describe('when workItemIid is not defined', () => {
    beforeEach(async () => {
      await createComponent({ workItemIid: null });
    });

    it('skips calling the work item query', () => {
      expect(successHandler).not.toHaveBeenCalled();
    });
  });

  describe('WorkItemStateBadge props', () => {
    describe('when `movedToWorkItemUrl` and `duplicatedToWorkItemUrl` exist', () => {
      let workItemAttributes;
      let stateBadgeProps;

      beforeEach(async () => {
        // We'll never populate all of these attributes because
        // a work item can only have one closed reason.
        // For simplicity we're passing all of them to easily assert
        // that the props are passed correctly.
        //
        // Leaves out promotedToEpicUrl because it's only available in
        // the EE work items query which is not using in FOSS_ONLY mode
        workItemAttributes = {
          movedToWorkItemUrl: 'http://example.com/moved',
          duplicatedToWorkItemUrl: 'http://example.com/duplicated',
        };
        await createComponent(workItemAttributes);
        stateBadgeProps = findWorkItemStateBadge().props();
      });

      it('passes URL props correctly', () => {
        Object.entries(workItemAttributes).forEach(([prop, url]) => {
          expect(stateBadgeProps[prop]).toBe(url);
        });
      });
    });
  });

  it('shows work item type metadata with type and icon', async () => {
    await createComponent();

    const {
      data: { namespace: { workItem } = {} },
    } = workItemByIidResponseFactory();

    expect(findWorkItemTypeIcon().props()).toMatchObject({
      showText: true,
      workItemType: workItem.workItemType.name,
    });
  });

  describe('created text', () => {
    describe('when available', () => {
      let author;

      beforeEach(async () => {
        [author] = mockAssignees;
        await createComponent({ author, externalAuthor: 'external_user@example.com' });
      });

      it('shows external author, author name and link', () => {
        expect(findCreatedAtText()).toBe(`created by external_user@example.com via ${author.name}`);
      });
    });

    it('shows author name and link', async () => {
      const author = {
        ...mockAssignees[0],
        id: 'gid://gitlab/User/99',
        webUrl: 'https://other.example.com/doe_I',
      };
      await createComponent({ author });

      expect(findCreatedAtText()).toBe(`created by ${author.name}`);
      expect(findAuthorLink().attributes('href')).toBe('/doe_I');
    });

    describe('when author is null', () => {
      beforeEach(async () => {
        await createComponent({ author: null });
      });

      it('shows created time', () => {
        expect(findCreatedAtText()).toBe('created');
      });
    });
  });

  describe('confidential badge', () => {
    describe('when the work item is confidential', () => {
      beforeEach(async () => {
        await createComponent({ confidential: true });
      });

      it('renders badge', () => {
        expect(findConfidentialityBadge().exists()).toBe(true);
      });
    });

    describe('when the work item is not confidential', () => {
      beforeEach(async () => {
        await createComponent({ confidential: false });
      });

      it('does not render badge', () => {
        expect(findConfidentialityBadge().exists()).toBe(false);
      });
    });

    describe.each`
      namespaceId                                      | workspaceType
      ${'gid://gitlab/Group/1'}                        | ${'group'}
      ${'gid://gitlab/Namespaces::ProjectNamespace/1'} | ${'project'}
    `('when the namespace ID is $namespaceId', ({ namespaceId, workspaceType }) => {
      beforeEach(async () => {
        await createComponent({ confidential: true, namespaceId });
      });

      it(`passes workspace type ${workspaceType}`, () => {
        expect(findConfidentialityBadge().props('workspaceType')).toBe(workspaceType);
      });
    });
  });

  describe('locked badge', () => {
    describe('when the work item is locked', () => {
      beforeEach(async () => {
        await createComponent({ discussionLocked: true });
      });

      it('renders', () => {
        expect(findLockedBadge().exists()).toBe(true);
      });
    });

    describe('when the work item is not locked', () => {
      beforeEach(async () => {
        await createComponent({ discussionLocked: false });
      });

      it('does not render', () => {
        expect(findLockedBadge().exists()).toBe(false);
      });
    });
  });

  describe('hidden badge', () => {
    describe('when the work item is hidden', () => {
      beforeEach(async () => {
        await createComponent({ hidden: true });
      });

      it('renders', () => {
        expect(findHiddenBadge().exists()).toBe(true);
      });
    });

    describe('when the work item is not hidden', () => {
      beforeEach(async () => {
        await createComponent({ hidden: false });
      });

      it('does not render', () => {
        expect(findHiddenBadge().exists()).toBe(false);
      });
    });
  });

  describe('imported badge', () => {
    describe('when the work item is imported', () => {
      beforeEach(async () => {
        await createComponent({ imported: true });
      });

      it('renders', () => {
        expect(findImportedBadge().exists()).toBe(true);
      });
    });

    describe('when the work item is not imported', () => {
      beforeEach(async () => {
        await createComponent({ imported: false });
      });

      it('does not render', () => {
        expect(findImportedBadge().exists()).toBe(false);
      });
    });
  });

  describe('when data comes from features', () => {
    it('renders locked badge from features.notes', async () => {
      await createComponent({
        features: {
          notes: { type: 'NOTES', discussionLocked: true, __typename: 'WorkItemWidgetNotes' },
        },
      });

      expect(findLockedBadge().exists()).toBe(true);
    });

    describe('when features.requester is present', () => {
      beforeEach(async () => {
        await createComponent({
          features: {
            requester: {
              type: 'REQUESTER',
              email: 'requester@example.com',
            },
          },
        });
      });

      it('shows "via email"', () => {
        expect(findCreatedAtText()).toBe('created via email');
      });
    });
  });
});
