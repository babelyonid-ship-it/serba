import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import LocalStorageSync from '~/vue_shared/components/local_storage_sync.vue';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import CollapsibleSection from '~/merge_request_dashboard/components/collapsible_section.vue';

describe('Merge request dashboard collapsible section', () => {
  let wrapper;

  const collapseToggle = () => wrapper.findComponentByTestId('crud-collapse-toggle');
  const sectionContent = () => wrapper.findByTestId('crud-body');
  const emptyState = () => wrapper.findByTestId('crud-empty');
  const findLocalStorageSync = () => wrapper.findComponent(LocalStorageSync);

  function createComponent({
    count = 3,
    hasMergeRequests = count > 0,
    loading = false,
    error = false,
  } = {}) {
    wrapper = shallowMountExtended(CollapsibleSection, {
      slots: {
        default: 'content',
      },
      propsData: {
        id: 'list',
        title: 'Approved',
        count,
        hasMergeRequests,
        loading,
        error,
      },
      stubs: {
        CrudComponent,
      },
    });
  }

  it('renders section', () => {
    createComponent();

    // Transform snapshot for Vue2 compatiblity
    expect(wrapper.html().replace(/ison=/g, 'is-on=')).toMatchSnapshot();
  });

  describe('when count is 0', () => {
    beforeEach(() => {
      createComponent({ count: 0 });
    });

    it('shows the empty state', () => {
      expect(emptyState().exists()).toBe(true);
    });
  });

  describe('when count is `null`', () => {
    beforeEach(() => {
      createComponent({ count: null });
    });

    it('displays badge as `-`', () => {
      expect(wrapper.findByTestId('merge-request-list-count').text()).toBe('-');
    });
  });

  it('expands collapsed content', async () => {
    createComponent({ count: 1 });

    collapseToggle().vm.$emit('click');

    await nextTick();

    expect(sectionContent().isVisible()).toBe(false);

    collapseToggle().vm.$emit('click');

    await nextTick();

    expect(sectionContent().isVisible()).toBe(true);
    expect(sectionContent().text()).toContain('content');
  });

  describe('when count is hidden', () => {
    beforeEach(() => {
      createComponent({ hasMergeRequests: true, count: null });
    });

    it('displays content', () => {
      expect(sectionContent().isVisible()).toBe(true);
    });
  });

  describe('when loading', () => {
    beforeEach(() => {
      createComponent({ hasMergeRequests: false, loading: true, count: null });
    });

    it('displays content', () => {
      expect(sectionContent().isVisible()).toBe(true);
    });
  });

  describe('when there are no merge requests, it is not loading and there is an error', () => {
    beforeEach(() => {
      createComponent({ count: 0, loading: false, error: true });
    });

    it('hides empty state', () => {
      expect(emptyState().exists()).toBe(false);
    });
  });

  describe('collapsed state sync', () => {
    describe('when local storage value is set to false', () => {
      beforeEach(async () => {
        createComponent({ count: 1 });

        findLocalStorageSync().vm.$emit('input', false);

        await nextTick();
      });

      it('collapses content', () => {
        expect(sectionContent().isVisible()).toBe(false);
      });
    });
  });
});
