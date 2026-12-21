import { GlButton, GlSprintf } from '@gitlab/ui';
import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent, RENDER_ALL_SLOTS_TEMPLATE } from 'helpers/stub_component';
import FeatureLibraryExplorePage from '~/super_sidebar/components/feature_library/feature_library_explore_page.vue';
import FeatureLibraryItem from '~/super_sidebar/components/feature_library/feature_library_item.vue';
import ScrollScrim from '~/vue_shared/components/scroll_scrim/scroll_scrim.vue';

describe('FeatureLibraryExplorePage', () => {
  let wrapper;

  const item = (id) => ({ id, title: id, description: `${id} description`, icon: 'rocket' });

  const buildPage = (overrides = {}) => ({
    plan: 'premium',
    highlights_title: 'Premium highlights',
    credits_title: 'Powered by GitLab Credits',
    highlights: [item('merge_controls')],
    credits: [item('duo_agent_platform')],
    categories: [
      { id: 'plan_menu', title: 'Plan', items: [item('roadmap'), item('epics')] },
      { id: 'secure_menu', title: 'Secure', items: [item('audit_events')] },
    ],
    ...overrides,
  });

  const createWrapper = (page = buildPage()) => {
    wrapper = shallowMountExtended(FeatureLibraryExplorePage, {
      propsData: { page },
      stubs: {
        ScrollScrim: stubComponent(ScrollScrim, { template: RENDER_ALL_SLOTS_TEMPLATE }),
        GlSprintf,
      },
      attachTo: document.body,
    });
  };

  const findSections = () => wrapper.findAllByTestId('feature-library-explore-section');
  const findHeadings = () => findSections().wrappers.map((w) => w.find('h3'));
  const findSectionTitles = () => findHeadings().map((w) => w.text());
  const findSectionItemIds = () =>
    findSections().wrappers.map((section) =>
      section.findAllComponents(FeatureLibraryItem).wrappers.map((w) => w.props('item').id),
    );
  const findChipGroup = () => wrapper.findByTestId('feature-library-explore-chips');
  const findChips = () => findChipGroup().findAllComponents(GlButton);
  const findChip = (title) => findChips().wrappers.find((w) => w.text() === title);
  const findPressedChipTitles = () =>
    findChips()
      .wrappers.filter((w) => w.attributes('aria-pressed') === 'true')
      .map((w) => w.text());
  const findScrollArea = () => wrapper.findByTestId('feature-library-explore-scroll-area');
  const findPanel = () => wrapper.findByTestId('feature-library-explore-panel');
  const findPanelSectionTitles = () =>
    findPanel()
      .findAllByTestId('feature-library-explore-section')
      .wrappers.map((w) => w.find('h3').text());

  describe('migration alert', () => {
    const findMigrationAlert = () =>
      wrapper.findComponentByTestId('feature-library-migration-alert');
    const findMigrationAlertLink = () =>
      wrapper.findComponentByTestId('feature-library-migration-alert-link');

    describe('when the page has no notice', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('is not shown', () => {
        expect(findMigrationAlert().exists()).toBe(false);
      });
    });

    describe('when the page has a notice', () => {
      beforeEach(() =>
        createWrapper(
          buildPage({
            notice: {
              text: 'To use these features, migrate to Enterprise Edition and upgrade to Premium. %{linkStart}Learn more%{linkEnd}',
              url: 'https://about.gitlab.com/gitlab-community-edition/',
              link_label: 'Learn more about GitLab Community Edition',
            },
          }),
        ),
      );

      it('renders a non-dismissible info alert with the notice text', () => {
        expect(findMigrationAlert().props()).toMatchObject({ variant: 'info', dismissible: false });
        expect(findMigrationAlert().text()).toContain(
          'To use these features, migrate to Enterprise Edition and upgrade to Premium.',
        );
      });

      it('renders the alert above the chips', () => {
        expect(findMigrationAlert().element.compareDocumentPosition(findChipGroup().element)).toBe(
          Node.DOCUMENT_POSITION_FOLLOWING,
        );
      });

      it('links the notice link text to the notice URL in a new tab', () => {
        expect(findMigrationAlertLink().props('showExternalIcon')).toBe(true);
        expect(findMigrationAlertLink().attributes()).toMatchObject({
          href: 'https://about.gitlab.com/gitlab-community-edition/',
          target: '_blank',
          'aria-label': 'Learn more about GitLab Community Edition',
        });
        expect(findMigrationAlertLink().text()).toBe('Learn more');
      });
    });
  });

  describe('with every section', () => {
    beforeEach(() => createWrapper());

    it('renders the highlights, then the credits, then each category, with their titles', () => {
      expect(findSectionTitles()).toEqual([
        'Premium highlights',
        'Powered by GitLab Credits',
        'Plan',
        'Secure',
      ]);
    });

    it('renders each section’s items in order', () => {
      expect(findSectionItemIds()).toEqual([
        ['merge_controls'],
        ['duo_agent_platform'],
        ['roadmap', 'epics'],
        ['audit_events'],
      ]);
    });

    it('renders every item with the explore variant', () => {
      const items = wrapper.findAllComponents(FeatureLibraryItem).wrappers;

      expect(items.length).toBeGreaterThan(0);
      expect(items.every((w) => w.props('variant') === 'explore')).toBe(true);
    });

    it('re-emits learn-more from an item', () => {
      wrapper.findAllComponents(FeatureLibraryItem).at(2).vm.$emit('learn-more', 'roadmap');

      expect(wrapper.emitted('learn-more')).toEqual([['roadmap']]);
    });

    it('renders the sections in a scroll area', () => {
      expect(findScrollArea().findAllByTestId('feature-library-explore-section')).toHaveLength(
        findSections().length,
      );
    });

    it('groups the highlights and credits in one panel, leaving the categories outside it', () => {
      expect(findPanelSectionTitles()).toEqual(['Premium highlights', 'Powered by GitLab Credits']);
    });
  });

  describe('panel tint', () => {
    it.each`
      plan          | tintClass
      ${'premium'}  | ${'feature-library-explore-tint-premium'}
      ${'ultimate'} | ${'feature-library-explore-tint-ultimate'}
    `('tints the panel with $tintClass on the $plan page', ({ plan, tintClass }) => {
      createWrapper(buildPage({ plan }));

      expect(findPanel().classes()).toEqual(
        expect.arrayContaining(['feature-library-explore-tint', tintClass]),
      );
    });

    it('adds no tint for a plan without one', () => {
      createWrapper(buildPage({ plan: 'free' }));

      expect(findPanel().classes()).not.toContain('feature-library-explore-tint');
    });
  });

  describe('without credits, as on self-managed', () => {
    beforeEach(() => createWrapper(buildPage({ credits: [] })));

    it('renders the highlights alone in the panel', () => {
      expect(findPanelSectionTitles()).toEqual(['Premium highlights']);
    });
  });

  describe('with empty sections', () => {
    beforeEach(() =>
      createWrapper(
        buildPage({
          highlights: [],
          credits: [],
          categories: [{ id: 'plan_menu', title: 'Plan', items: [item('roadmap')] }],
        }),
      ),
    );

    it('renders only the sections that have items', () => {
      expect(findSectionTitles()).toEqual(['Plan']);
    });

    it('renders no panel', () => {
      expect(findPanel().exists()).toBe(false);
    });
  });

  describe('section chips', () => {
    const findFilterStatus = () => wrapper.findByTestId('feature-library-explore-filter-status');

    const clickChip = async (title) => {
      findChip(title).vm.$emit('click');
      await nextTick();
    };

    beforeEach(() => {
      createWrapper();
      findScrollArea().element.scrollTo = jest.fn();
    });

    it('renders "All", then a chip per category in page order', () => {
      expect(findChips().wrappers.map((w) => w.text())).toEqual(['All', 'Plan', 'Secure']);
    });

    it('labels the chip group as a filter', () => {
      expect(findChipGroup().attributes()).toMatchObject({
        role: 'group',
        'aria-label': 'Filter features by category',
      });
    });

    it('renders the chips as small tertiary buttons, like the catalog filters', () => {
      expect(
        findChips().wrappers.every(
          (chip) => chip.props('category') === 'tertiary' && chip.props('size') === 'small',
        ),
      ).toBe(true);
    });

    it.each`
      description                                   | highlights                  | counts
      ${'with distinct features'}                   | ${[item('merge_controls')]} | ${[5, 2, 1]}
      ${'when a highlight repeats a category item'} | ${[item('roadmap')]}        | ${[4, 2, 1]}
    `(
      'shows the number of features on each chip, counting each once under "All", $description',
      ({ highlights, counts }) => {
        createWrapper(buildPage({ highlights }));

        expect(findChips().wrappers.map((w) => w.props('count'))).toEqual(counts);
      },
    );

    it('renders a divider between each pair of chips', () => {
      expect(wrapper.findAllByTestId('feature-library-explore-chip-divider')).toHaveLength(
        findChips().length - 1,
      );
    });

    it('gives "All" no separate accessible name', () => {
      expect(findChip('All').attributes('aria-label')).toBeUndefined();
    });

    it('starts with "All" pressed', () => {
      expect(findPressedChipTitles()).toEqual(['All']);
      expect(findChip('All').props('selected')).toBe(true);
      expect(findChip('Plan').props('selected')).toBe(false);
    });

    it('marks the selected chip as pressed, not as the current location', () => {
      expect(findChips().wrappers.map((w) => w.attributes('aria-current'))).toEqual([
        undefined,
        undefined,
        undefined,
      ]);
    });

    it('shows every section under "All"', () => {
      expect(findSectionTitles()).toEqual([
        'Premium highlights',
        'Powered by GitLab Credits',
        'Plan',
        'Secure',
      ]);
      expect(findFilterStatus().text()).toBe('');
    });

    describe('when a category chip is pressed', () => {
      beforeEach(() => clickChip('Plan'));

      it('shows that category alone, without its heading or the panel, like the catalog', () => {
        expect(findSectionItemIds()).toEqual([['roadmap', 'epics']]);
        expect(findHeadings().every((heading) => !heading.exists())).toBe(true);
        expect(findPanel().exists()).toBe(false);
      });

      it('presses the chip', () => {
        expect(findPressedChipTitles()).toEqual(['Plan']);
      });

      it('announces how many features it shows', () => {
        expect(findFilterStatus().text()).toBe('Showing 2 features in Plan');
      });

      it('scrolls back to the top', () => {
        expect(findScrollArea().element.scrollTo).toHaveBeenCalledWith({ top: 0 });
      });

      it('announces one feature in the singular', async () => {
        await clickChip('Secure');

        expect(findFilterStatus().text()).toBe('Showing 1 feature in Secure');
      });

      describe.each(['All', 'Plan'])('when %s is pressed', (title) => {
        beforeEach(async () => {
          await clickChip(title);
        });

        it('shows every section again', () => {
          expect(findPressedChipTitles()).toEqual(['All']);
          expect(findSectionTitles()).toEqual([
            'Premium highlights',
            'Powered by GitLab Credits',
            'Plan',
            'Secure',
          ]);
          expect(findFilterStatus().text()).toBe('');
        });
      });
    });
  });

  describe('without categories', () => {
    beforeEach(() => createWrapper(buildPage({ categories: [] })));

    it('renders no chips', () => {
      expect(findChipGroup().exists()).toBe(false);
    });
  });
});
