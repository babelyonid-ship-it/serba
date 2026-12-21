<script>
import { GlAlert, GlButton, GlLink, GlSprintf } from '@gitlab/ui';
import { s__, n__, sprintf } from '~/locale';
import ScrollScrim from '~/vue_shared/components/scroll_scrim/scroll_scrim.vue';
import { EXPLORE_TINT_CLASSES, ITEM_VARIANTS } from './constants';
import FeatureLibraryItem from './feature_library_item.vue';

const ALL_SECTIONS = 'all';

export default {
  name: 'FeatureLibraryExplorePage',
  components: { GlAlert, GlButton, GlLink, GlSprintf, ScrollScrim, FeatureLibraryItem },
  props: {
    page: {
      type: Object,
      required: true,
    },
  },
  emits: ['learn-more'],
  data() {
    return {
      selectedChipId: ALL_SECTIONS,
    };
  },
  computed: {
    sections() {
      return [...this.panelSections, ...this.categorySections];
    },
    panelSections() {
      const {
        highlights,
        credits,
        highlights_title: highlightsTitle,
        credits_title: creditsTitle,
      } = this.page;

      return [
        { key: 'highlights', title: highlightsTitle, items: highlights },
        { key: 'credits', title: creditsTitle, items: credits },
      ].filter((section) => section.items.length > 0);
    },
    panelClasses() {
      return [this.$options.panelBaseClasses, EXPLORE_TINT_CLASSES[this.page.plan]];
    },
    sectionGroups() {
      return [
        { key: 'panel', sections: this.panelSections },
        { key: 'categories', sections: this.categorySections },
      ].filter((group) => group.sections.length > 0);
    },
    categorySections() {
      return this.page.categories
        .filter(({ items }) => items.length > 0)
        .map(({ id, title, items }) => ({ key: `category-${id}`, title, items }));
    },
    // The highlights and credits sections open the page, so "All" covers them.
    sectionChips() {
      const allItemIds = new Set(this.sections.flatMap(({ items }) => items.map(({ id }) => id)));

      return [
        {
          id: ALL_SECTIONS,
          title: s__('FeatureLibrary|All'),
          count: allItemIds.size,
        },
        ...this.categorySections.map(({ key, title, items }) => ({
          id: key,
          title,
          count: items.length,
        })),
      ];
    },
    selectedSection() {
      if (this.selectedChipId === ALL_SECTIONS) return null;

      return this.categorySections.find(({ key }) => key === this.selectedChipId) || null;
    },
    visibleSectionGroups() {
      return this.selectedSection
        ? [{ key: 'categories', sections: [this.selectedSection] }]
        : this.sectionGroups;
    },
    filterStatusMessage() {
      if (!this.selectedSection) return '';

      const count = this.selectedSection.items.length;
      return sprintf(
        n__(
          'FeatureLibrary|Showing %{count} feature in %{category}',
          'FeatureLibrary|Showing %{count} features in %{category}',
          count,
        ),
        { count, category: this.selectedSection.title },
      );
    },
  },
  methods: {
    isChipSelected(chipId) {
      return this.selectedChipId === chipId;
    },
    onChipClick(chipId) {
      this.selectedChipId = this.isChipSelected(chipId) ? ALL_SECTIONS : chipId;
      this.$refs.scrollArea.$el.scrollTo({ top: 0 });
    },
  },
  exploreVariant: ITEM_VARIANTS.EXPLORE,
  panelHeadingClasses: 'gl-m-0 gl-p-3 gl-text-sm gl-font-semibold gl-text-default',
  categoryHeadingClasses:
    'gl-mx-0 gl-mb-3 gl-mt-0 gl-rounded-lg gl-border-1 gl-border-solid gl-border-subtle gl-bg-subtle gl-px-4 gl-py-3 gl-text-sm gl-font-bold gl-leading-16 gl-text-default',
  panelBaseClasses:
    'gl-mb-3 gl-mt-4 gl-rounded-2xl gl-border-1 gl-border-solid gl-border-subtle gl-bg-subtle gl-p-3 gl-pb-2',
};
</script>

<template>
  <div class="gl-flex gl-min-h-0 gl-grow gl-flex-col" data-testid="feature-library-explore-page">
    <gl-alert
      v-if="page.notice"
      variant="info"
      :dismissible="false"
      class="gl-mb-5 gl-shrink-0"
      data-testid="feature-library-migration-alert"
    >
      <gl-sprintf :message="page.notice.text">
        <template #link="{ content }">
          <gl-link
            :href="page.notice.url"
            target="_blank"
            show-external-icon
            :aria-label="page.notice.link_label"
            data-testid="feature-library-migration-alert-link"
            >{{ content }}</gl-link
          >
        </template>
      </gl-sprintf>
    </gl-alert>
    <div
      v-if="categorySections.length > 0"
      role="group"
      :aria-label="s__('FeatureLibrary|Filter features by category')"
      data-testid="feature-library-explore-chips"
      class="-gl-ml-2 gl-flex gl-shrink-0 gl-gap-2 gl-overflow-x-auto gl-px-2 gl-py-3"
    >
      <template v-for="(chip, index) in sectionChips">
        <span
          v-if="index > 0"
          :key="`divider-${chip.id}`"
          aria-hidden="true"
          class="gl-border-l gl-my-2 gl-shrink-0 gl-border-l-dropdown-divider"
          data-testid="feature-library-explore-chip-divider"
        ></span>
        <gl-button
          :key="chip.id"
          category="tertiary"
          size="small"
          class="gl-shrink-0"
          :count="chip.count"
          :count-sr-text="n__('FeatureLibrary|feature', 'FeatureLibrary|features', chip.count)"
          :selected="isChipSelected(chip.id)"
          :aria-pressed="isChipSelected(chip.id) ? 'true' : 'false'"
          data-testid="feature-library-explore-chip"
          @click="onChipClick(chip.id)"
        >
          {{ chip.title }}
        </gl-button>
      </template>
    </div>
    <div
      role="status"
      aria-live="polite"
      aria-atomic="true"
      data-testid="feature-library-explore-filter-status"
      class="gl-sr-only"
    >
      {{ filterStatusMessage }}
    </div>
    <scroll-scrim
      ref="scrollArea"
      data-testid="feature-library-explore-scroll-area"
      class="feature-library-scroll-area -gl-mx-5 gl-min-h-0 gl-grow"
    >
      <div class="gl-flex gl-flex-col gl-px-5">
        <div
          v-for="group in visibleSectionGroups"
          :key="group.key"
          :class="group.key === 'panel' ? panelClasses : null"
          :data-testid="group.key === 'panel' ? 'feature-library-explore-panel' : null"
        >
          <section
            v-for="section in group.sections"
            :key="section.key"
            data-testid="feature-library-explore-section"
            :class="group.key === 'panel' ? 'gl-mb-3' : 'gl-mt-4 gl-pb-4'"
          >
            <h3
              v-if="!selectedSection"
              :class="
                group.key === 'panel'
                  ? $options.panelHeadingClasses
                  : $options.categoryHeadingClasses
              "
            >
              {{ section.title }}
            </h3>
            <ul
              class="gl-grid gl-list-none gl-grid-cols-1 gl-gap-3 gl-p-0 sm:gl-grid-cols-2 md:gl-grid-cols-3"
              :class="{ 'gl-mb-0': group.key !== 'panel' }"
            >
              <feature-library-item
                v-for="item in section.items"
                :key="item.id"
                :item="item"
                :variant="$options.exploreVariant"
                :solid-background="group.key === 'panel'"
                @learn-more="$emit('learn-more', $event)"
              />
            </ul>
          </section>
        </div>
      </div>
    </scroll-scrim>
  </div>
</template>
