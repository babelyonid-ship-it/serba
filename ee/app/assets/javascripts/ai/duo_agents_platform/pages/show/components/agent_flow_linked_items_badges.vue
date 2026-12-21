<script>
import { debounce } from 'lodash-es';
import { GlBadge, GlButton, GlResizeObserverDirective } from '@gitlab/ui';
import { __, n__, sprintf } from '~/locale';
import { openLinkedItemRoute } from 'ee/ai/duo_agents_platform/utils/linked_items';

// Room reserved at the end of the first badge row for the "+N more" button
const MORE_BUTTON_RESERVE_PX = 80;
const MEASURE_DEBOUNCE_MS = 100;

export default {
  name: 'AgentFlowLinkedItemsBadges',
  components: {
    GlBadge,
    GlButton,
  },
  directives: {
    GlResizeObserver: GlResizeObserverDirective,
  },
  props: {
    rows: {
      type: Array,
      required: true,
    },
  },
  data() {
    return {
      expandedRows: {},
      isMeasuring: false,
      firstRowCounts: {},
    };
  },
  watch: {
    rows() {
      this.measureRows();
    },
  },
  created() {
    this.debouncedMeasureRows = debounce(this.measureRows, MEASURE_DEBOUNCE_MS);
  },
  mounted() {
    this.measureRows();
  },
  beforeUnmount() {
    this.debouncedMeasureRows.cancel();
  },
  methods: {
    onBadgeClick(event, item) {
      openLinkedItemRoute(event, item, this.$router);
    },
    hiddenCountFor(row) {
      const firstRowCount = this.firstRowCounts[row.id];
      if (firstRowCount === undefined) return 0;

      return Math.max(row.items.length - firstRowCount, 0);
    },
    isRowExpanded(row) {
      return Boolean(this.expandedRows[row.id]);
    },
    toggleRow(row) {
      this.expandedRows = { ...this.expandedRows, [row.id]: !this.isRowExpanded(row) };
    },
    isBadgeVisible(row, index) {
      if (this.isRowExpanded(row) || this.isMeasuring) return true;

      const firstRowCount = this.firstRowCounts[row.id];
      return firstRowCount === undefined || index < firstRowCount;
    },
    toggleButtonText(row) {
      if (this.isRowExpanded(row)) return __('Show less');

      const count = this.hiddenCountFor(row);
      return sprintf(n__('DuoAgentsPlatform|+%d more', 'DuoAgentsPlatform|+%d more', count), count);
    },
    async measureRows() {
      this.isMeasuring = true;
      await this.$nextTick();

      const counts = {};
      this.rows.forEach((row) => {
        const [container] = this.$refs[row.id] || [];
        const badges = container
          ? Array.from(container.children).filter((child) =>
              Object.hasOwn(child.dataset, 'linkedItemBadge'),
            )
          : [];
        if (!badges.length) return;

        const firstRowTop = badges[0].offsetTop;
        let fit = badges.filter((badge) => badge.offsetTop === firstRowTop).length;

        if (fit < badges.length) {
          const containerRight = container.getBoundingClientRect().right;
          while (
            fit > 1 &&
            badges[fit - 1].getBoundingClientRect().right + MORE_BUTTON_RESERVE_PX > containerRight
          ) {
            fit -= 1;
          }
        }

        counts[row.id] = fit;
      });

      this.firstRowCounts = counts;
      this.isMeasuring = false;
    },
  },
};
</script>
<template>
  <dl
    v-gl-resize-observer="debouncedMeasureRows"
    class="gl-m-0 gl-flex gl-flex-col gl-gap-3"
    data-testid="linked-items-badges"
  >
    <div v-for="row in rows" :key="row.id" class="gl-flex gl-gap-4">
      <dt class="gl-min-w-10 gl-shrink-0 gl-font-normal gl-text-subtle">
        {{ row.label }}
      </dt>
      <dd
        :ref="row.id"
        class="gl-m-0 gl-flex gl-min-w-0 gl-flex-wrap gl-items-center gl-gap-2"
        :data-testid="row.id"
      >
        <gl-badge
          v-for="(item, index) in row.items"
          v-show="isBadgeVisible(row, index)"
          :key="item.id"
          :href="item.href"
          :icon="item.icon"
          icon-size="sm"
          data-linked-item-badge
          @click="onBadgeClick($event, item)"
        >
          <span class="gl-truncate">{{ item.text }}</span>
        </gl-badge>
        <div v-if="hiddenCountFor(row)" :class="isRowExpanded(row) ? 'gl-w-full' : 'gl-contents'">
          <gl-button
            variant="link"
            :aria-expanded="isRowExpanded(row) ? 'true' : 'false'"
            :data-testid="`${row.id}-toggle`"
            @click="toggleRow(row)"
          >
            {{ toggleButtonText(row) }}
          </gl-button>
        </div>
      </dd>
    </div>
  </dl>
</template>
