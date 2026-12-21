import { shallowMount } from '@vue/test-utils';
import MockAdapter from 'axios-mock-adapter';
import { nextTick } from 'vue';
import waitForPromises from 'helpers/wait_for_promises';
import axios from '~/lib/utils/axios_utils';
import InstanceProjectsDropdown from 'ee/security_orchestration/components/shared/instance_projects_dropdown.vue';
import BaseItemsDropdown from 'ee/security_orchestration/components/shared/base_items_dropdown.vue';
import Api from '~/api';

jest.mock('~/api');

describe('InstanceProjectsDropdown', () => {
  let wrapper;
  let mockAxios;

  const mockProjects = [
    { id: 1, name: 'Project 1', path_with_namespace: 'group/project-1' },
    { id: 2, name: 'Project 2', path_with_namespace: 'group/project-2' },
  ];

  const createComponent = (props = {}) => {
    wrapper = shallowMount(InstanceProjectsDropdown, {
      propsData: {
        selected: [],
        disabled: false,
        state: true,
        ...props,
      },
    });
  };

  const findBaseDropdown = () => wrapper.findComponent(BaseItemsDropdown);

  beforeEach(() => {
    mockAxios = new MockAdapter(axios);
    Api.projects = jest.fn().mockResolvedValue({
      data: mockProjects,
      headers: { 'x-total': '2', 'x-page': '1', 'x-per-page': '20', 'x-next-page': '2' },
    });
    Api.project = jest.fn();
  });

  afterEach(() => {
    mockAxios.restore();
  });

  describe('initialization', () => {
    it('displays projects on creation', async () => {
      createComponent();
      await waitForPromises();

      const items = findBaseDropdown().props('items');
      expect(items).toHaveLength(2);
      expect(items[0].text).toBe('Project 1');
      expect(items[1].text).toBe('Project 2');
    });

    it('passes correct props to BaseItemsDropdown', async () => {
      createComponent({ disabled: true, state: false });
      await waitForPromises();

      const baseDropdown = findBaseDropdown();
      expect(baseDropdown.props()).toMatchObject({
        multiple: true,
        disabled: true,
        category: 'secondary',
        variant: 'danger',
        headerText: 'Select projects',
        loading: false,
        searching: false,
      });
    });

    it('shows loading state during initial fetch', async () => {
      // Mock delayed response
      let resolvePromise;
      Api.projects.mockImplementation(
        () =>
          new Promise((resolve) => {
            resolvePromise = resolve;
          }),
      );

      createComponent();
      await nextTick();

      expect(findBaseDropdown().props('loading')).toBe(true);

      // Resolve the promise
      resolvePromise({
        data: mockProjects,
        headers: { 'x-total': '2', 'x-page': '1', 'x-per-page': '20' },
      });
      await waitForPromises();

      expect(findBaseDropdown().props('loading')).toBe(false);
    });

    it('passes correct items to BaseItemsDropdown', async () => {
      createComponent();
      await waitForPromises();

      const baseDropdown = findBaseDropdown();
      expect(baseDropdown.props('items')).toEqual([
        {
          fullPath: 'group/project-1',
          id: 1,
          text: 'Project 1',
          value: 1,
        },
        {
          fullPath: 'group/project-2',
          id: 2,
          text: 'Project 2',
          value: 2,
        },
      ]);
    });

    it('applies correct styling based on state prop', async () => {
      createComponent({ state: false });
      await waitForPromises();

      const baseDropdown = findBaseDropdown();
      expect(baseDropdown.props('category')).toBe('secondary');
      expect(baseDropdown.props('variant')).toBe('danger');
    });

    describe('when state is valid', () => {
      let baseDropdown;

      beforeEach(async () => {
        createComponent({ state: true });
        await waitForPromises();

        baseDropdown = findBaseDropdown();
      });

      it('applies correct styling', () => {
        expect(baseDropdown.props('category')).toBe('primary');
        expect(baseDropdown.props('variant')).toBe('default');
      });
    });
  });

  describe('search functionality', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    describe('when search event is emitted', () => {
      beforeEach(async () => {
        await findBaseDropdown().vm.$emit('search', 'Project 1');
        await waitForPromises();
      });

      it('filters projects', () => {
        expect(Api.projects).toHaveBeenNthCalledWith(2, 'Project 1', expect.objectContaining({}));
      });
    });

    it('shows searching state during search', async () => {
      // Mock a delayed API response for search that will have no pagination
      let resolvePromise;
      Api.projects.mockImplementation(
        () =>
          new Promise((resolve) => {
            resolvePromise = resolve;
          }),
      );

      const baseDropdown = findBaseDropdown();
      await baseDropdown.vm.$emit('search', 'searching');
      expect(baseDropdown.props('searching')).toBe(true);

      resolvePromise({
        data: [{ id: 1, name: 'Searched Project', path_with_namespace: 'group/searched' }],
        headers: { 'x-total': '1', 'x-page': '1', 'x-per-page': '20' },
      });
      await waitForPromises();

      expect(baseDropdown.props('searching')).toBe(false);
    });

    it('filters items based on search in template', async () => {
      createComponent();
      await waitForPromises();

      const baseDropdown = findBaseDropdown();
      await baseDropdown.vm.$emit('search', 'Project 1');
      await waitForPromises();

      // Should show filtered results in the dropdown
      const items = baseDropdown.props('items');
      expect(items).toHaveLength(1);
      expect(items[0].text).toBe('Project 1');
    });
  });

  describe('infinite scroll', () => {
    describe('when bottom-reached is emitted for pagination', () => {
      beforeEach(async () => {
        createComponent();
        await waitForPromises();
      });

      it('maintains items', async () => {
        expect(findBaseDropdown().props('items')).toHaveLength(2);

        await findBaseDropdown().vm.$emit('bottom-reached');
        await waitForPromises();

        expect(Api.projects).toHaveBeenCalledWith('', expect.objectContaining({ page: 2 }));
      });
    });

    describe('when hasNextPage is true', () => {
      beforeEach(async () => {
        createComponent();
        await waitForPromises();
      });

      it('shows infinite scroll', () => {
        expect(findBaseDropdown().props('infiniteScroll')).toBe(true);
      });
    });

    describe('when hasNextPage is false', () => {
      beforeEach(() => {
        Api.projects.mockResolvedValue({
          data: mockProjects,
          headers: { 'x-total': '2', 'x-page': '1', 'x-per-page': '20' },
        });
      });

      it('hides infinite scroll', async () => {
        createComponent();
        await nextTick();

        expect(findBaseDropdown().props('infiniteScroll')).toBe(false);
      });
    });

    describe('when on the last page', () => {
      beforeEach(() => {
        Api.projects.mockResolvedValue({
          data: mockProjects,
          headers: { 'x-total': '2', 'x-page': '1', 'x-per-page': '20', 'x-next-page': '' },
        });
      });

      it('hides infinite scroll', async () => {
        createComponent();
        await waitForPromises();

        expect(findBaseDropdown().props('infiniteScroll')).toBe(false);
      });
    });

    describe('when the response has no X-Total header', () => {
      beforeEach(() => {
        Api.projects.mockResolvedValue({
          data: mockProjects,
          headers: { 'x-page': '1', 'x-per-page': '20', 'x-next-page': '2' },
        });
      });

      it('pages on X-Next-Page', async () => {
        createComponent();
        await waitForPromises();

        expect(findBaseDropdown().props('infiniteScroll')).toBe(true);

        await findBaseDropdown().vm.$emit('bottom-reached');
        await waitForPromises();

        expect(Api.projects).toHaveBeenCalledWith('', expect.objectContaining({ page: 2 }));
      });
    });
  });

  describe('project selection', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    describe('when BaseItemsDropdown emits select', () => {
      beforeEach(async () => {
        await findBaseDropdown().vm.$emit('select', [1, 2]);
      });

      it('emits selected projects', () => {
        expect(wrapper.emitted('select')).toEqual([[mockProjects]]);
      });
    });

    describe('when BaseItemsDropdown emits reset', () => {
      beforeEach(async () => {
        await findBaseDropdown().vm.$emit('reset');
      });

      it('resets selection', () => {
        expect(wrapper.emitted('select')).toEqual([[[]]]);
      });
    });

    it('handles select-all event from BaseItemsDropdown', async () => {
      await findBaseDropdown().vm.$emit('select-all', [1, 2]);
      expect(wrapper.emitted('select')).toEqual([[mockProjects]]);
    });

    it('shows correct selected projects in template', async () => {
      createComponent({ selected: [1] });
      await waitForPromises();

      const baseDropdown = findBaseDropdown();
      expect(baseDropdown.props('selected')).toEqual([1]);
    });

    describe('when the selection changes', () => {
      beforeEach(async () => {
        Api.project.mockRejectedValue(new Error('not found'));

        createComponent({ selected: [1, 404] });
        await waitForPromises();

        await findBaseDropdown().vm.$emit('select', [1]);
      });

      it('keeps selections that could not be loaded', () => {
        expect(wrapper.emitted('select').at(-1)).toEqual([[mockProjects[0], { id: 404 }]]);
      });
    });

    describe('when the selection is cleared', () => {
      beforeEach(async () => {
        Api.project.mockRejectedValue(new Error('not found'));

        createComponent({ selected: [404] });
        await waitForPromises();

        await findBaseDropdown().vm.$emit('reset');
      });

      it('drops selections that could not be loaded', () => {
        expect(wrapper.emitted('select').at(-1)).toEqual([[]]);
      });
    });

    it('displays selected projects that were not initially loaded', async () => {
      Api.project.mockResolvedValue({
        data: { id: 3, name: 'Project 3', path_with_namespace: 'group/project-3' },
      });

      createComponent({ selected: [1, 3] });
      await waitForPromises();

      const items = findBaseDropdown().props('items');
      const itemIds = items.map(({ id }) => id);
      expect(itemIds).toContain(1);
      expect(itemIds).toContain(3);
    });
  });

  describe('error handling', () => {
    describe('when initial API call fails', () => {
      beforeEach(async () => {
        Api.projects.mockRejectedValue(new Error('API Error'));

        createComponent();
        await waitForPromises();
      });

      it('emits projects-query-error', () => {
        expect(wrapper.emitted('projects-query-error')).toHaveLength(1);
      });
    });

    it('handles individual project fetch errors gracefully', async () => {
      Api.project.mockRejectedValue(new Error('Project not found'));

      createComponent({ selected: [999] });
      await waitForPromises();

      expect(wrapper.emitted('projects-query-error')).toHaveLength(1);
    });

    describe('when one project fetch fails', () => {
      beforeEach(async () => {
        Api.project
          .mockRejectedValueOnce(new Error('Project not found'))
          .mockResolvedValueOnce({ data: { id: 4, name: 'Project 4' } });

        createComponent({ selected: [999, 4] });
        await waitForPromises();
      });

      it('continues loading other projects', () => {
        expect(wrapper.emitted('projects-query-error')).toHaveLength(1);
      });
    });
  });
});
