import { nextTick } from 'vue';
import { GlButtonGroup, GlButton, GlCollapsibleListbox } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import QuickAccessWidget from '~/homepage/components/quick_access_widget.vue';
import RecentlyViewedItems from '~/homepage/components/recently_viewed_items.vue';
import ProjectsList from '~/homepage/components/projects_list.vue';

describe('QuickAccessWidget', () => {
  let wrapper;

  const createComponent = () => {
    wrapper = shallowMountExtended(QuickAccessWidget);
  };

  const findTabButtonGroup = () =>
    wrapper
      .findAllComponents(GlButtonGroup)
      .wrappers.find((w) => w.attributes('role') === 'tablist');
  const findRecentlyViewedItemsTab = () =>
    findTabButtonGroup()
      .findAllComponents(GlButton)
      .wrappers.find((w) => w.text() === 'Recently viewed');
  const findProjectsTab = () =>
    findTabButtonGroup()
      .findAllComponents(GlButton)
      .wrappers.find((w) => w.text() === 'Projects');
  const findRecentlyViewedItems = () => wrapper.findComponent(RecentlyViewedItems);
  const findProjectsList = () => wrapper.findComponent(ProjectsList);
  const findProjectSourceListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findProjectLimitButtons = () =>
    wrapper.findComponent(GlCollapsibleListbox).findAllComponents(GlButton);
  const findProjectLimitButton = (limit) =>
    findProjectLimitButtons().wrappers.find((w) => w.text() === String(limit));

  const clickProjectsTab = async () => {
    findProjectsTab().vm.$emit('click');
    await nextTick();
  };

  const clickRecentlyViewedTab = async () => {
    findRecentlyViewedItemsTab().vm.$emit('click');
    await nextTick();
  };

  const clickProjectLimitButton = async (limit) => {
    findProjectLimitButton(limit).vm.$emit('click');
    await nextTick();
  };

  describe('tab switching', () => {
    beforeEach(() => {
      localStorage.clear();
      createComponent();
    });

    it('shows recently viewed by default', () => {
      expect(findRecentlyViewedItemsTab().props('selected')).toBe(true);
      expect(findRecentlyViewedItems().exists()).toBe(true);
      expect(findProjectsList().exists()).toBe(false);
    });

    describe('when tab clicked', () => {
      beforeEach(async () => {
        await clickProjectsTab();
      });

      it('switches to projects', () => {
        expect(findProjectsTab().props('selected')).toBe(true);
        expect(findProjectsList().exists()).toBe(true);
        expect(findRecentlyViewedItems().exists()).toBe(false);
      });
    });

    it('switches back to recently viewed', async () => {
      await clickProjectsTab();
      await clickRecentlyViewedTab();

      expect(findRecentlyViewedItemsTab().props('selected')).toBe(true);
      expect(findRecentlyViewedItems().exists()).toBe(true);
    });
  });

  describe('localStorage persistence', () => {
    beforeEach(() => {
      localStorage.clear();
    });

    afterEach(() => {
      if (wrapper) {
        wrapper.destroy();
      }
    });

    it('persists and restores active view', async () => {
      createComponent();
      await clickProjectsTab();

      expect(findProjectsList().exists()).toBe(true);

      wrapper.destroy();
      createComponent();

      expect(findProjectsList().exists()).toBe(true);
    });

    it('defaults to recently viewed for invalid stored view', () => {
      localStorage.setItem('homepage_quick_access_active_view', 'invalid-view');
      createComponent();

      expect(findRecentlyViewedItems().exists()).toBe(true);
    });

    it('persists and restores selected project sources', async () => {
      createComponent();
      await clickProjectsTab();

      const listbox = findProjectSourceListbox();
      listbox.vm.$emit('select', ['STARRED']);
      await nextTick();

      expect(findProjectsList().props('selectedSources')).toEqual(['STARRED']);

      wrapper.destroy();
      createComponent();

      expect(findProjectsList().props('selectedSources')).toEqual(['STARRED']);
    });
  });

  describe('project source filtering', () => {
    beforeEach(() => {
      localStorage.clear();
      createComponent();
    });

    it('shows project source listbox only on projects tab', async () => {
      expect(findProjectSourceListbox().exists()).toBe(false);

      await clickProjectsTab();

      expect(findProjectSourceListbox().exists()).toBe(true);
    });

    it('hides project source listbox on recently viewed tab', async () => {
      await clickProjectsTab();
      expect(findProjectSourceListbox().exists()).toBe(true);

      await clickRecentlyViewedTab();
      expect(findProjectSourceListbox().exists()).toBe(false);
    });

    it('defaults to frecent projects', async () => {
      await clickProjectsTab();

      expect(findProjectsList().props('selectedSources')).toEqual(['FRECENT']);
    });

    describe('when listbox selection changes', () => {
      beforeEach(async () => {
        await clickProjectsTab();
        const listbox = findProjectSourceListbox();
        listbox.vm.$emit('select', ['STARRED']);
        await nextTick();
      });

      it('updates project sources', () => {
        expect(findProjectsList().props('selectedSources')).toEqual(['STARRED']);
      });
    });

    describe('when all sources are deselected', () => {
      beforeEach(async () => {
        await clickProjectsTab();
        const listbox = findProjectSourceListbox();
        listbox.vm.$emit('select', []);
        await nextTick();
      });

      it('falls back to frecent', () => {
        expect(findProjectsList().props('selectedSources')).toEqual(['FRECENT']);
      });
    });
  });

  describe('project limit', () => {
    beforeEach(() => {
      localStorage.clear();
      createComponent();
    });

    describe('when button clicked', () => {
      beforeEach(async () => {
        await clickProjectsTab();
        await clickProjectLimitButton(15);
      });

      it('updates project limit', () => {
        expect(findProjectsList().props('projectLimit')).toBe(15);
      });
    });

    it('persists and restores project limit', async () => {
      await clickProjectsTab();
      await clickProjectLimitButton(20);

      wrapper.destroy();
      createComponent();
      await clickProjectsTab();

      expect(findProjectsList().props('projectLimit')).toBe(20);
    });
  });
});
