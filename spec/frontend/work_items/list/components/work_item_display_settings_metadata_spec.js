import { GlDisclosureDropdownItem, GlSearchBoxByType, GlToggle } from '@gitlab/ui';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import WorkItemDisplaySettingsMetadata from '~/work_items/list/components/work_item_display_settings_metadata.vue';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import {
  WORK_ITEM_LIST_PREFERENCES_METADATA_FIELDS as ALL_METADATA_FIELDS,
  WORK_ITEM_LIST_PREFERENCES_METADATA_FIELDS_SORTED as ALL_METADATA_FIELDS_SORTED,
  METADATA_KEYS,
  VIEW_MODE_BOARD,
  VIEW_MODE_LIST,
} from '~/work_items/constants';

// Board-only fields (e.g. AI session) never show up in the list view.
const WORK_ITEM_LIST_PREFERENCES_METADATA_FIELDS = ALL_METADATA_FIELDS.filter(
  (field) => !field.isBoardOnly,
);
const WORK_ITEM_LIST_PREFERENCES_METADATA_FIELDS_SORTED = ALL_METADATA_FIELDS_SORTED.filter(
  (field) => !field.isBoardOnly,
);

const firstAlphabeticalKey = WORK_ITEM_LIST_PREFERENCES_METADATA_FIELDS_SORTED[0].key;

const licensedFeatures = {
  hasIssuableHealthStatusFeature: true,
  hasIterationsFeature: true,
  hasIssueWeightsFeature: true,
  hasStatusFeature: true,
};

describe('WorkItemDisplaySettingsMetadata', () => {
  let wrapper;
  const { bindInternalEventDocument } = useMockInternalEventsTracking();

  const createComponent = ({ mountFn = shallowMountExtended, props = {}, provide = {} } = {}) => {
    wrapper = mountFn(WorkItemDisplaySettingsMetadata, {
      provide: { ...licensedFeatures, ...provide },
      propsData: {
        namespacePreferences: { hiddenMetadataKeys: [] },
        isServiceDeskList: false,
        isSignedIn: true,
        ...props,
      },
    });
  };

  const findShownSection = () => wrapper.findByTestId('shown-preferences');
  const findHiddenSection = () => wrapper.findByTestId('hidden-preferences');
  const findDropdownItems = () => wrapper.findAllComponents(GlDisclosureDropdownItem);
  const findToggles = () => wrapper.findAllComponents(GlToggle);
  const findFirstDropdownItem = () => findDropdownItems().at(0);
  const findSearchBox = () => wrapper.findComponent(GlSearchBoxByType);
  const findNoFieldsFound = () => wrapper.findByTestId('no-fields-found');

  it('renders a toggle for every setting field', () => {
    createComponent();

    expect(findToggles()).toHaveLength(WORK_ITEM_LIST_PREFERENCES_METADATA_FIELDS.length);
  });

  it('renders all fields in the list view', () => {
    createComponent({ props: { viewMode: VIEW_MODE_LIST } });

    expect(findToggles()).toHaveLength(WORK_ITEM_LIST_PREFERENCES_METADATA_FIELDS.length);
  });

  it('renders only board-applicable metadata fields in the board view', () => {
    createComponent({ props: { viewMode: VIEW_MODE_BOARD } });

    const boardApplicableFields = ALL_METADATA_FIELDS.filter(
      (field) => field.isAvailableInBoard && !field.isBoardOnly,
    );
    const labels = findToggles().wrappers.map((t) => t.props('label'));

    expect(findToggles()).toHaveLength(boardApplicableFields.length);
    expect(labels).not.toContain('Comments');
    expect(labels).not.toContain('Popularity');
    expect(labels).not.toContain('AI session');
  });

  describe('licensed fields', () => {
    const toggleLabels = () => findToggles().wrappers.map((t) => t.props('label'));

    describe.each`
      label          | feature
      ${'Health'}    | ${'hasIssuableHealthStatusFeature'}
      ${'Iteration'} | ${'hasIterationsFeature'}
      ${'Weight'}    | ${'hasIssueWeightsFeature'}
      ${'Status'}    | ${'hasStatusFeature'}
    `('when $feature is false', ({ label, feature }) => {
      beforeEach(() => {
        createComponent({ provide: { [feature]: false } });
      });

      it('does not render the matching toggle', () => {
        expect(toggleLabels()).not.toContain(label);
        expect(findToggles()).toHaveLength(WORK_ITEM_LIST_PREFERENCES_METADATA_FIELDS.length - 1);
      });
    });

    describe('when all features are licensed', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders the Health, Iteration and Weight toggles', () => {
        expect(toggleLabels()).toEqual(expect.arrayContaining(['Health', 'Iteration', 'Weight']));
      });
    });

    describe('when the namespace has no licensed features', () => {
      beforeEach(() => {
        createComponent({
          provide: {
            hasIssuableHealthStatusFeature: false,
            hasIterationsFeature: false,
            hasIssueWeightsFeature: false,
            hasStatusFeature: false,
          },
        });
      });

      it('renders none of the licensed toggles', () => {
        ['Health', 'Iteration', 'Weight', 'Status'].forEach((label) => {
          expect(toggleLabels()).not.toContain(label);
        });
        expect(findToggles()).toHaveLength(WORK_ITEM_LIST_PREFERENCES_METADATA_FIELDS.length - 4);
      });
    });
  });

  describe('AI session field', () => {
    const aiSessionLabel = ALL_METADATA_FIELDS.find(
      (f) => f.key === METADATA_KEYS.AI_SESSION,
    ).label;
    const toggleLabels = () => findToggles().wrappers.map((t) => t.props('label'));

    describe('when the flag is on and Duo remote flows are available', () => {
      beforeEach(() => {
        createComponent({
          props: { viewMode: VIEW_MODE_BOARD },
          provide: {
            duoRemoteFlowsAvailability: true,
            glFeatures: { planningViewBoardAiSessions: true },
          },
        });
      });

      it('renders in the board view', () => {
        expect(toggleLabels()).toContain(aiSessionLabel);
      });
    });

    describe('when the flag is off', () => {
      beforeEach(() => {
        createComponent({
          props: { viewMode: VIEW_MODE_BOARD },
          provide: {
            duoRemoteFlowsAvailability: true,
            glFeatures: { planningViewBoardAiSessions: false },
          },
        });
      });

      it('does not render in the board view', () => {
        expect(toggleLabels()).not.toContain(aiSessionLabel);
      });
    });

    describe('when in the list view', () => {
      beforeEach(() => {
        createComponent({
          props: { viewMode: VIEW_MODE_LIST },
          provide: {
            duoRemoteFlowsAvailability: true,
            glFeatures: { planningViewBoardAiSessions: true },
          },
        });
      });

      it('does not render, though Duo remote flows are available', () => {
        expect(toggleLabels()).not.toContain(aiSessionLabel);
      });
    });
  });

  describe('shown/hidden grouping', () => {
    describe('when no fields are hidden', () => {
      beforeEach(() => {
        createComponent({ mountFn: mountExtended });
      });

      it('renders only the shown section', () => {
        expect(findShownSection().exists()).toBe(true);
        expect(findHiddenSection().exists()).toBe(false);
      });
    });

    describe('when at least one field is hidden', () => {
      beforeEach(() => {
        createComponent({
          mountFn: mountExtended,
          props: { namespacePreferences: { hiddenMetadataKeys: [firstAlphabeticalKey] } },
        });
      });

      it('renders both sections', () => {
        expect(findShownSection().exists()).toBe(true);
        expect(findHiddenSection().exists()).toBe(true);
      });
    });

    describe('when every field is hidden', () => {
      beforeEach(() => {
        createComponent({
          mountFn: mountExtended,
          props: {
            namespacePreferences: {
              hiddenMetadataKeys: WORK_ITEM_LIST_PREFERENCES_METADATA_FIELDS.map((f) => f.key),
            },
          },
        });
      });

      it('renders only the hidden section', () => {
        expect(findShownSection().exists()).toBe(false);
        expect(findHiddenSection().exists()).toBe(true);
      });
    });

    it('sorts toggles alphabetically by label across both sections', () => {
      const hidden = WORK_ITEM_LIST_PREFERENCES_METADATA_FIELDS_SORTED.slice(0, 2).map(
        (f) => f.key,
      );
      createComponent({
        mountFn: mountExtended,
        props: { namespacePreferences: { hiddenMetadataKeys: hidden } },
      });

      const labelsInOrder = findToggles().wrappers.map((t) => t.props('label'));
      const expectedHiddenLabels = WORK_ITEM_LIST_PREFERENCES_METADATA_FIELDS_SORTED.filter((f) =>
        hidden.includes(f.key),
      ).map((f) => f.label);
      const expectedShownLabels = WORK_ITEM_LIST_PREFERENCES_METADATA_FIELDS_SORTED.filter(
        (f) => !hidden.includes(f.key),
      ).map((f) => f.label);

      expect(labelsInOrder).toEqual([...expectedShownLabels, ...expectedHiddenLabels]);
    });
  });

  describe('fields search', () => {
    it('correctly filters toggles', async () => {
      createComponent({ mountFn: mountExtended });

      await findSearchBox().vm.$emit('input', 'lab');

      const labels = findToggles().wrappers.map((t) => t.props('label'));
      expect(labels).toEqual(['Labels']);
    });

    it('restores the full list after the search is cleared', async () => {
      createComponent({ mountFn: mountExtended });
      const totalFields = findToggles().length;

      await findSearchBox().vm.$emit('input', 'lab');
      expect(findToggles()).toHaveLength(1);

      await findSearchBox().vm.$emit('input', '');
      expect(findToggles()).toHaveLength(totalFields);
    });

    describe('when no matches exist', () => {
      beforeEach(async () => {
        createComponent({ mountFn: mountExtended });
        await findSearchBox().vm.$emit('input', 'no-match');
      });

      it('shows the no fields found state', () => {
        expect(findNoFieldsFound().exists()).toBe(true);
        expect(findShownSection().exists()).toBe(false);
        expect(findHiddenSection().exists()).toBe(false);
      });
    });
  });

  describe('when a field is toggled', () => {
    beforeEach(() => {
      createComponent();
    });

    it('emits the new hidden fields', async () => {
      findFirstDropdownItem().vm.$emit('action');
      await waitForPromises();

      expect(wrapper.emitted('update-settings')).toEqual([
        [{ hiddenMetadataKeys: [firstAlphabeticalKey] }],
      ]);
    });

    describe('when a field is hidden', () => {
      let trackEventSpy;

      beforeEach(async () => {
        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));
        findFirstDropdownItem().vm.$emit('action');
        await waitForPromises();
      });

      it('tracks work_item_metadata_field_hidden', () => {
        expect(trackEventSpy).toHaveBeenCalledWith(
          'work_item_metadata_field_hidden',
          { property: firstAlphabeticalKey },
          undefined,
        );
      });
    });
  });

  describe('when the user cannot save preferences', () => {
    beforeEach(() => {
      createComponent({ props: { isSignedIn: false } });
    });

    it('emits the new hidden fields without tracking', async () => {
      const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

      findFirstDropdownItem().vm.$emit('action');
      await waitForPromises();

      expect(wrapper.emitted('update-settings')).toEqual([
        [{ hiddenMetadataKeys: [firstAlphabeticalKey] }],
      ]);
      expect(trackEventSpy).not.toHaveBeenCalled();
    });
  });

  describe.each([true, false])('when isSignedIn is %s', (isSignedIn) => {
    beforeEach(() => {
      createComponent({
        props: {
          isSignedIn,
          namespacePreferences: { hiddenMetadataKeys: [firstAlphabeticalKey] },
        },
      });
    });

    it('shows a hidden field without tracking', async () => {
      const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

      findHiddenSection().findComponent(GlDisclosureDropdownItem).vm.$emit('action');
      await waitForPromises();

      expect(wrapper.emitted('update-settings')).toEqual([[{ hiddenMetadataKeys: [] }]]);
      expect(trackEventSpy).not.toHaveBeenCalled();
    });
  });
});
