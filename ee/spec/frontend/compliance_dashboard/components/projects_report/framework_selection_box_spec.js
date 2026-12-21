import { GlButton, GlCollapsibleListbox } from '@gitlab/ui';
import { mount, ErrorWrapper } from '@vue/test-utils';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { captureException } from '~/sentry/sentry_browser_wrapper';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';

import { createAlert } from '~/alert';
import { createComplianceFrameworksReportResponse } from 'ee_jest/compliance_dashboard/mock_data';
import getComplianceFrameworksCompactQuery from 'ee/compliance_dashboard/components/projects_report/graphql/get_compliance_frameworks_compact.query.graphql';
import FrameworkSelectionBox from 'ee/compliance_dashboard/components/projects_report/framework_selection_box.vue';

jest.mock('~/sentry/sentry_browser_wrapper');
jest.mock('~/alert');

Vue.use(VueApollo);
describe('FrameworkSelectionBox component', () => {
  let wrapper;
  let apolloProvider;

  const mockedResponse = createComplianceFrameworksReportResponse();
  // for testing filtering
  mockedResponse.data.namespace.complianceFrameworks.nodes[0].name = 'PCI-DSS';
  const getComplianceFrameworkQueryResponse = jest.fn().mockResolvedValue(mockedResponse);
  const framework = mockedResponse.data.namespace.complianceFrameworks.nodes[0];
  const findNewFrameworkButton = () =>
    wrapper
      .findAllComponents(GlButton)
      .wrappers.find((w) => w.text().includes('Create a new framework')) ?? new ErrorWrapper();

  const createComponent = (props) => {
    apolloProvider = createMockApollo([
      [getComplianceFrameworksCompactQuery, getComplianceFrameworkQueryResponse],
    ]);

    wrapper = mount(FrameworkSelectionBox, {
      apolloProvider,
      propsData: {
        groupPath: 'group-path',
        isFrameworkCreatingEnabled: true,
        ...props,
      },
    });
  };

  beforeEach(() => {
    getComplianceFrameworkQueryResponse.mockClear();
  });

  describe('when disabled prop is true', () => {
    beforeEach(() => {
      createComponent({ disabled: true });
    });

    it('sets underlying listbox as disabled', () => {
      expect(wrapper.findComponent(GlCollapsibleListbox).props('disabled')).toBe(true);
    });
  });

  describe('when selection is not provided', () => {
    beforeEach(() => {
      createComponent();
    });

    it('sets toggle-text as default one', () => {
      expect(wrapper.findComponent(GlCollapsibleListbox).props('toggleText')).toBe(
        FrameworkSelectionBox.i18n.frameworksDropdownPlaceholder,
      );
    });
  });

  describe('when framework is selected', () => {
    beforeEach(async () => {
      createComponent({ selected: [framework.id] });
      await waitForPromises();
    });

    it('sets toggle-text to framework name', () => {
      expect(wrapper.findComponent(GlCollapsibleListbox).props('toggleText')).toBe(framework.name);
    });
  });

  describe('when no framework is selected', () => {
    beforeEach(async () => {
      createComponent({ selected: [] });
      await waitForPromises();
    });

    it('sets toggle-text to placeholder', () => {
      expect(wrapper.findComponent(GlCollapsibleListbox).props('toggleText')).toBe(
        'Select frameworks',
      );
    });
  });

  describe('when selection is changed', () => {
    beforeEach(async () => {
      createComponent({ selected: [framework.id] });
      await nextTick();
    });

    it('updates listbox prop selected', () => {
      expect(wrapper.findComponent(GlCollapsibleListbox).props('selected')).toMatchObject([
        framework.id,
      ]);
    });
  });

  it('emits selected framework from underlying listbox', () => {
    createComponent();

    wrapper.findComponent(GlCollapsibleListbox).vm.$emit('select', 'framework-id');
    expect(wrapper.emitted('select').at(-1)).toStrictEqual(['framework-id']);
  });

  describe('when the selection changed and user clicks outside', () => {
    beforeEach(() => {
      createComponent();
      wrapper.findComponent(GlCollapsibleListbox).vm.$emit('select', 'framework-id-1');
      wrapper.findComponent(GlCollapsibleListbox).vm.$emit('hidden');
    });

    it('emits update event with selected frameworks', () => {
      expect(wrapper.emitted('update').at(-1)).toStrictEqual(['framework-id-1']);
    });
  });
  describe('when the selection have not changed', () => {
    beforeEach(() => {
      createComponent();
      wrapper.findComponent(GlCollapsibleListbox).vm.$emit('select', []);
      wrapper.findComponent(GlCollapsibleListbox).vm.$emit('hidden');
    });

    it('does not emit update event', () => {
      expect(wrapper.emitted('update')).toBeUndefined();
    });
  });

  it('filters framework list for underlying listbox', async () => {
    createComponent();

    await waitForPromises();

    wrapper.findComponent(GlCollapsibleListbox).vm.$emit('search', 'PCI');
    await nextTick();

    // only "PCI-DSS" from fixture matches
    expect(wrapper.findComponent(GlCollapsibleListbox).props('items')).toHaveLength(1);
  });

  it('sets listbox to loading while loading list of elements', () => {
    createComponent();

    expect(wrapper.findComponent(GlCollapsibleListbox).props('loading')).toBe(true);
  });

  it('reports error to sentry', async () => {
    const ERROR = new Error('Network error');
    getComplianceFrameworkQueryResponse.mockRejectedValue(ERROR);

    createComponent();

    await waitForPromises();

    expect(captureException).toHaveBeenCalledWith(ERROR);
    expect(createAlert).toHaveBeenCalled();
  });

  it('has a new framework button', () => {
    createComponent();

    expect(findNewFrameworkButton().exists()).toBe(true);
  });

  it('clicking new framework button emits create event', () => {
    createComponent();

    findNewFrameworkButton().vm.$emit('click');

    expect(wrapper.emitted('create')).toHaveLength(1);
  });

  describe('when framework editing disabled', () => {
    beforeEach(() => {
      createComponent({ isFrameworkCreatingEnabled: false });
    });

    it('does not have a new framework button', () => {
      expect(findNewFrameworkButton().exists()).toBe(false);
    });
  });
});
