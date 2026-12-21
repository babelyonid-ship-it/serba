import { GlCollapsibleListbox, GlDisclosureDropdown } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import { TYPE_EPIC, TYPE_ISSUE, TYPE_MERGE_REQUEST, TYPE_TEST_CASE } from '~/issues/constants';
import DropdownContentsCreateView from '~/sidebar/components/labels/labels_select_widget/dropdown_contents_create_view.vue';
import EditToggleButton from '~/sidebar/components/labels/labels_select_widget/edit_toggle_button.vue';
import DropdownValue from '~/sidebar/components/labels/labels_select_widget/dropdown_value.vue';
import EmbeddedLabelsList from '~/sidebar/components/labels/labels_select_widget/embedded_labels_list.vue';
import DropdownContents from '~/sidebar/components/labels/labels_select_widget/dropdown_contents.vue';
import issueLabelsQuery from '~/sidebar/components/labels/labels_select_widget/graphql/issue_labels.query.graphql';
import projectLabelsQuery from '~/sidebar/components/labels/labels_select_widget/graphql/project_labels.query.graphql';
import updateIssueLabelsMutation from '~/boards/graphql/issue_set_labels.mutation.graphql';
import updateMergeRequestLabelsMutation from '~/sidebar/queries/update_merge_request_labels.mutation.graphql';
import issuableLabelsSubscription from 'ee_else_ce/sidebar/queries/issuable_labels.subscription.graphql';
import updateEpicLabelsMutation from '~/sidebar/components/labels/labels_select_widget/graphql/epic_update_labels.mutation.graphql';
import updateTestCaseLabelsMutation from '~/sidebar/components/labels/labels_select_widget/graphql/update_test_case_labels.mutation.graphql';
import LabelsSelectRoot from '~/sidebar/components/labels/labels_select_widget/labels_select_root.vue';
import {
  mockConfig,
  issuableLabelsQueryResponse,
  updateLabelsMutationResponse,
  issuableLabelsSubscriptionResponse,
  workspaceLabelsQueryResponse,
  mockLabels,
  mockRegularLabel,
} from './mock_data';

jest.mock('~/alert');

Vue.use(VueApollo);

// Stub that renders toggle and footer slots so their buttons are accessible in tests.
const GlCollapsibleListboxStub = stubComponent(GlCollapsibleListbox, {
  template: `
    <div>
      <slot name="toggle" :accessibility-attributes="{}" />
      <slot name="footer" />
    </div>
  `,
});

// Stub that renders toggle and default slots so buttons inside are accessible in tests.
const GlDisclosureDropdownStub = stubComponent(GlDisclosureDropdown, {
  template: `<div><slot name="toggle" :accessibility-attributes="{}" /><slot /></div>`,
});

const successfulQueryHandler = jest.fn().mockResolvedValue(issuableLabelsQueryResponse);
const successfulLabelsQueryHandler = jest.fn().mockResolvedValue(workspaceLabelsQueryResponse);
const successfulMutationHandler = jest.fn().mockResolvedValue(updateLabelsMutationResponse);
const subscriptionHandler = jest.fn().mockResolvedValue(issuableLabelsSubscriptionResponse);
const errorQueryHandler = jest.fn().mockRejectedValue('Houston, we have a problem');

const updateLabelsMutation = {
  [TYPE_ISSUE]: updateIssueLabelsMutation,
  [TYPE_MERGE_REQUEST]: updateMergeRequestLabelsMutation,
  [TYPE_EPIC]: updateEpicLabelsMutation,
  [TYPE_TEST_CASE]: updateTestCaseLabelsMutation,
};

describe('LabelsSelectRoot', () => {
  let wrapper;

  const findListbox = () => wrapper.findComponent(GlCollapsibleListboxStub);
  const findCreateFormDropdown = () => wrapper.findComponent(GlDisclosureDropdownStub);
  const findEditButton = () => wrapper.findComponent(EditToggleButton);
  const findDropdownValue = () => wrapper.findComponent(DropdownValue);
  const findEmbeddedLabelsList = () => wrapper.findComponent(EmbeddedLabelsList);
  const findDropdownContents = () => wrapper.findComponent(DropdownContents);
  const findCreateView = () => wrapper.findComponent(DropdownContentsCreateView);
  const findCreateLabelButton = () => wrapper.findComponentByTestId('create-label');

  const createComponent = ({
    config = mockConfig,
    slots = {},
    issuableType = TYPE_ISSUE,
    queryHandler = successfulQueryHandler,
    labelsQueryHandler = successfulLabelsQueryHandler,
    mutationHandler = successfulMutationHandler,
  } = {}) => {
    const mockApollo = createMockApollo([
      [issueLabelsQuery, queryHandler],
      [projectLabelsQuery, labelsQueryHandler],
      [updateLabelsMutation[issuableType], mutationHandler],
      [issuableLabelsSubscription, subscriptionHandler],
    ]);

    wrapper = shallowMountExtended(LabelsSelectRoot, {
      slots,
      apolloProvider: mockApollo,
      propsData: {
        ...config,
        issuableType,
        labelCreateType: 'project',
        workspaceType: 'project',
      },
      stubs: {
        GlCollapsibleListbox: GlCollapsibleListboxStub,
        GlDisclosureDropdown: GlDisclosureDropdownStub,
      },
      provide: {
        canUpdate: true,
        allowLabelEdit: true,
        allowLabelCreate: true,
        allowScopedLabels: false,
        labelsManagePath: 'test/manage',
      },
    });
  };

  it('renders component with classes `labels-select-wrapper gl-relative`', () => {
    createComponent();
    expect(wrapper.classes()).toEqual(['labels-select-wrapper', 'gl-relative']);
  });

  describe.each`
    variant         | cssClass
    ${'standalone'} | ${'is-standalone'}
    ${'embedded'}   | ${'is-embedded'}
  `('when `state.variant` is "$variant"', ({ variant, cssClass }) => {
    beforeEach(async () => {
      createComponent({
        config: { ...mockConfig, variant },
      });

      await nextTick();
    });

    it('renders component root element with the variant CSS class', () => {
      expect(wrapper.classes()).toContain(cssClass);
    });
  });

  describe('when the collapsed sidebar icon requests the labels dropdown', () => {
    it('emits `toggle-collapse`', async () => {
      createComponent();
      await waitForPromises();

      document.dispatchEvent(new Event('toggleSidebarRevealLabelsDropdown'));
      await nextTick();

      expect(wrapper.emitted('toggle-collapse')).toEqual([[]]);
    });
  });

  describe('if dropdown variant is `sidebar`', () => {
    it('renders the listbox and the edit toggle button', () => {
      createComponent();
      expect(findListbox().exists()).toBe(true);
      expect(findEditButton().exists()).toBe(true);
    });

    describe('when labels are fetched successfully', () => {
      beforeEach(async () => {
        createComponent();
        await waitForPromises();
      });

      it('renders dropdown value component with the fetched labels', () => {
        expect(findDropdownValue().exists()).toBe(true);
        expect(findDropdownValue().props('selectedLabels')).toEqual([
          {
            __typename: 'Label',
            color: '#330066',
            description: null,
            id: 'gid://gitlab/ProjectLabel/1',
            title: 'Label1',
            textColor: '#000000',
          },
        ]);
      });

      it('emits `label-removed` event on dropdown value label remove event', () => {
        const label = { id: 'gid://gitlab/ProjectLabel/1' };
        findDropdownValue().vm.$emit('label-removed', label);
        expect(wrapper.emitted('label-removed')).toEqual([[label]]);
      });

      describe('when the dropdown value emits `on-collapsed-value-click`', () => {
        beforeEach(() => {
          findDropdownValue().vm.$emit('on-collapsed-value-click');
        });

        it('emits `toggle-collapse`', () => {
          expect(wrapper.emitted('toggle-collapse')).toEqual([[]]);
        });
      });

      it('passes None to the dropdown value as the empty text', () => {
        expect(findDropdownValue().text()).toBe('None');
      });
    });

    describe('when a default slot is passed', () => {
      beforeEach(async () => {
        createComponent({ slots: { default: 'No labels' } });
        await waitForPromises();
      });

      it('passes the slot to the dropdown value as the empty text', () => {
        expect(findDropdownValue().text()).toBe('No labels');
      });
    });

    describe('when query is rejected', () => {
      beforeEach(async () => {
        createComponent({ queryHandler: errorQueryHandler });
        await waitForPromises();
      });

      it('creates alert with error message', () => {
        expect(createAlert).toHaveBeenCalledWith({ message: 'Error fetching labels.' });
      });
    });

    describe('listbox interaction', () => {
      it('reflects the toggled selection on the listbox', async () => {
        createComponent();
        const ids = ['gid://gitlab/ProjectLabel/1', 'gid://gitlab/ProjectLabel/2'];
        findListbox().vm.$emit('select', ids);
        await nextTick();
        expect(findListbox().props('selected')).toEqual(ids);
      });

      describe('when the listbox closes with no changes', () => {
        beforeEach(async () => {
          createComponent();
          await waitForPromises();
          findListbox().vm.$emit('hidden');
          await waitForPromises();
        });

        it('does not submit a mutation', () => {
          expect(successfulMutationHandler).not.toHaveBeenCalled();
        });
      });

      describe('when the listbox closes with changed selection', () => {
        beforeEach(async () => {
          createComponent();
          await waitForPromises();
          findListbox().vm.$emit('select', ['gid://gitlab/ProjectLabel/2']);
          findListbox().vm.$emit('hidden');
          await waitForPromises();
        });

        it('submits a mutation', () => {
          expect(successfulMutationHandler).toHaveBeenCalled();
        });
      });

      describe('when the user searches', () => {
        beforeEach(async () => {
          createComponent();
          findListbox().vm.$emit('shown');
          await waitForPromises();
          findListbox().vm.$emit('search', 'Label');
          await nextTick();
        });

        it('shows flat search results', () => {
          expect(findListbox().props('items')).not.toContainEqual(
            expect.objectContaining({ text: 'Selected' }),
          );
        });

        describe('when a selection is made', () => {
          beforeEach(async () => {
            findListbox().vm.$emit('select', ['gid://gitlab/ProjectLabel/1']);
            await nextTick();
          });

          it('restores the grouped Selected/All list', () => {
            expect(findListbox().props('items')[0]).toMatchObject({ text: 'Selected' });
          });
        });
      });
    });

    describe('create label form', () => {
      const openCreateForm = async () => {
        findCreateLabelButton().vm.$emit('click', new Event('click'));
        await nextTick();
      };

      describe('before the create button is clicked', () => {
        beforeEach(() => {
          createComponent();
        });

        it('does not show the create form dropdown', () => {
          expect(findCreateFormDropdown().exists()).toBe(false);
          expect(findCreateView().exists()).toBe(false);
        });
      });

      describe('when the create button is clicked', () => {
        beforeEach(async () => {
          createComponent();
          await openCreateForm();
        });

        it('shows the create form dropdown and hides the listbox', () => {
          expect(findListbox().exists()).toBe(false);
          expect(findCreateFormDropdown().exists()).toBe(true);
          expect(findCreateView().exists()).toBe(true);
        });
      });

      describe('when `hide-create-view` is emitted', () => {
        beforeEach(async () => {
          createComponent();
          await openCreateForm();
          findCreateView().vm.$emit('hide-create-view');
          await nextTick();
        });

        it('restores the listbox', () => {
          expect(findCreateFormDropdown().exists()).toBe(false);
          expect(findListbox().exists()).toBe(true);
        });
      });

      describe('when the disclosure dropdown is dismissed', () => {
        beforeEach(async () => {
          createComponent();
          await openCreateForm();
          findCreateFormDropdown().vm.$emit('hidden');
          await nextTick();
        });

        it('restores the listbox', () => {
          expect(findCreateFormDropdown().exists()).toBe(false);
          expect(findListbox().exists()).toBe(true);
        });
      });

      it('auto-selects the created label and hides the form', async () => {
        createComponent();
        await openCreateForm();
        const newLabel = { id: 'gid://gitlab/ProjectLabel/99', title: 'New', color: '#FF0000' };
        findCreateView().vm.$emit('label-created', newLabel);
        await nextTick();
        expect(findCreateFormDropdown().exists()).toBe(false);
        expect(findListbox().props('selected')).toContain(newLabel.id);
      });
    });
  });

  describe('if dropdown variant is `embedded`', () => {
    it('shows the embedded labels list', () => {
      createComponent({
        config: { ...mockConfig, iid: '', variant: 'embedded', showEmbeddedLabelsList: true },
      });

      expect(findEmbeddedLabelsList().props()).toMatchObject({
        disabled: false,
        selectedLabels: [],
        allowLabelRemove: false,
        labelsFilterBasePath: mockConfig.labelsFilterBasePath,
        labelsFilterParam: mockConfig.labelsFilterParam,
      });
    });

    it('passes the selected labels if provided', () => {
      createComponent({
        config: {
          ...mockConfig,
          iid: '',
          variant: 'embedded',
          showEmbeddedLabelsList: true,
          selectedLabels: mockLabels,
        },
      });

      expect(findEmbeddedLabelsList().props('selectedLabels')).toStrictEqual(mockLabels);
      expect(findDropdownContents().props('selectedLabels')).toStrictEqual(mockLabels);
    });

    describe('when the embedded list triggers a removal', () => {
      beforeEach(() => {
        createComponent({
          config: {
            ...mockConfig,
            iid: '',
            variant: 'embedded',
            showEmbeddedLabelsList: true,
            selectedLabels: [mockRegularLabel],
          },
        });
        findEmbeddedLabelsList().vm.$emit('label-removed', [mockRegularLabel.id]);
      });

      it('emits the `label-removed`', () => {
        expect(wrapper.emitted('label-removed')).toStrictEqual([[[mockRegularLabel.id]]]);
      });
    });
  });

  describe('when the listbox closes with a selection and iid is not set', () => {
    let id;

    beforeEach(async () => {
      createComponent({ config: { ...mockConfig, iid: undefined } });
      id = 'gid://gitlab/ProjectLabel/1';
      findListbox().vm.$emit('select', [id]);
      findListbox().vm.$emit('hidden');
      await nextTick();
    });

    it('emits `update-selected-labels`', () => {
      expect(wrapper.emitted('update-selected-labels')).toEqual([[{ labels: [{ id }] }]]);
    });
  });

  describe.each`
    issuableType
    ${TYPE_ISSUE}
    ${TYPE_MERGE_REQUEST}
    ${TYPE_EPIC}
    ${TYPE_TEST_CASE}
  `('when updating labels for $issuableType', ({ issuableType }) => {
    const labelId = 'gid://gitlab/ProjectLabel/2';

    it('sets the loading state on the edit button while mutation is in progress', async () => {
      createComponent({ issuableType });
      await nextTick();
      findListbox().vm.$emit('select', [labelId]);
      findListbox().vm.$emit('hidden');
      await nextTick();

      expect(findEditButton().props('loading')).toBe(true);
    });

    it('updates labels correctly after successful mutation', async () => {
      createComponent({ issuableType });
      await nextTick();
      findListbox().vm.$emit('select', [labelId]);
      findListbox().vm.$emit('hidden');
      await waitForPromises();

      expect(findDropdownValue().props('selectedLabels')).toEqual(
        updateLabelsMutationResponse.data.updateIssuableLabels.issuable.labels.nodes,
      );
    });

    it('displays an error if the mutation was rejected', async () => {
      createComponent({ issuableType, mutationHandler: errorQueryHandler });
      await nextTick();
      findListbox().vm.$emit('select', [labelId]);
      findListbox().vm.$emit('hidden');
      await waitForPromises();

      expect(createAlert).toHaveBeenCalledWith({
        captureError: true,
        error: expect.anything(),
        message: 'An error occurred while updating labels.',
      });
    });

    describe('when the subscription is triggered', () => {
      beforeEach(async () => {
        createComponent();
        await waitForPromises();
      });

      it('emits `update-selected-labels` event', () => {
        expect(wrapper.emitted('update-selected-labels')).toEqual([
          [
            {
              id: '1',
              labels: issuableLabelsSubscriptionResponse.data.issuableLabelsUpdated.labels.nodes,
            },
          ],
        ]);
      });
    });
  });
});
