<script>
import { captureException } from '~/sentry/sentry_browser_wrapper';
import { fetchPolicies } from '~/lib/graphql';
import getWorkforceHierarchiesQuery from '../graphql/workforce_hierarchies.query.graphql';
import getWorkforceUnitsByIdQuery from '../graphql/workforce_units_by_id.query.graphql';
import WorkforceUnitPicker from './workforce_unit_picker.vue';

// 20 pages of 1,000 units. A larger tenant is cut short rather than loaded without end.
const MAX_UNIT_PAGES = 20;
// 10 pages of the default 100 hierarchies each, for the same reason.
const MAX_HIERARCHY_PAGES = 10;
// The most IDs the `ids` argument accepts.
const MAX_LOOKUP_IDS = 1000;

const toUnit = ({ id, name, parentId }) => ({ id, name, parentId });

export default {
  name: 'WorkforceUnitFilter',
  components: {
    WorkforceUnitPicker,
  },
  props: {
    // Selected unit GIDs.
    value: {
      type: Array,
      required: false,
      default: () => [],
    },
    // The units a previous load listed, so a remount does not fetch every page again.
    preloaded: {
      type: Array,
      required: false,
      default: null,
    },
  },
  // `ready` is emitted once the selection given at creation is checked, carrying whether the user
  // has a hierarchy and the selected units they can read. `loaded` carries every unit listed for
  // browsing. `error` carries the failure and whether `ready` came before it.
  emits: ['input', 'ready', 'loaded', 'error'],
  data() {
    return {
      listed: this.preloaded ?? [],
      // The units of the selection given at creation, which the list can lack when it is cut short.
      selected: [],
      hasHierarchy: false,
      // A selection is checked even when the units are handed over, and the picker waits for it.
      isLoading: !this.preloaded || this.value.length > 0,
    };
  },
  computed: {
    units() {
      const listedIds = new Set(this.listed.map(({ id }) => id));

      return [...this.listed, ...this.selected.filter(({ id }) => !listedIds.has(id))];
    },
    // Most users have no hierarchy, so the control is held back while loading unless a selection
    // is waiting to be shown; otherwise it would flash in and shift the filter bar.
    isShown() {
      return (
        this.units.length > 0 || (this.isLoading && (this.value.length > 0 || this.hasHierarchy))
      );
    },
  },
  async created() {
    // Not reactive. A filter that was remounted or removed stops loading the pages of its list.
    this.isUnmounting = false;

    const hadSelection = this.value.length > 0;
    // Started before the selection is awaited, so the two load side by side. It never rejects,
    // because a failure while the selection is still awaited would go unhandled.
    const listing = this.preloaded
      ? null
      : this.loadUnits().then(
          (units) => ({ units }),
          (error) => ({ error }),
        );

    if (hadSelection && !(await this.checkSelection())) return;

    if (listing) {
      const { units, error } = await listing;
      if (this.isUnmounting) return;

      if (error) {
        this.isLoading = false;
        this.reportError(error, hadSelection);
        return;
      }

      this.listed = units;
      this.$emit('loaded', units);
    }

    this.isLoading = false;
    if (!hadSelection) this.$emit('ready', this.listed.length > 0, []);
  },
  beforeUnmount() {
    this.isUnmounting = true;
  },
  methods: {
    reportError(error, isSelectionChecked = false) {
      captureException(error);
      this.$emit('error', error, isSelectionChecked);
    },
    async checkSelection() {
      try {
        const { hasHierarchy, units } = await this.loadUnitsById(this.value);
        this.hasHierarchy = hasHierarchy;
        this.selected = units;
        this.$emit('ready', hasHierarchy, units);

        return true;
      } catch (error) {
        // Hidden, as the page takes no selection from a filter that failed.
        this.listed = [];
        this.isLoading = false;
        this.reportError(error);

        return false;
      }
    },
    // Units can belong to any hierarchy the user can read, so the hierarchies are paged until
    // every ID is found. IDs that match no unit the user can read are not returned.
    async loadUnitsById(ids) {
      const wanted = [...new Set(ids)].slice(0, MAX_LOOKUP_IDS);
      const units = [];
      let hasHierarchy = false;
      let hierarchiesAfter = null;

      for (let pages = 1; ; pages += 1) {
        // eslint-disable-next-line no-await-in-loop
        const { data } = await this.$apollo.query({
          query: getWorkforceUnitsByIdQuery,
          variables: { ids: wanted, hierarchiesAfter },
          fetchPolicy: fetchPolicies.NETWORK_ONLY,
        });
        const hierarchies = data.workforceHierarchies?.nodes ?? [];
        const pageInfo = data.workforceHierarchies?.pageInfo;
        // A page whose cursor did not advance repeats the one before, so its units are already found.
        if (pages > 1 && pageInfo?.endCursor === hierarchiesAfter) break;

        hasHierarchy = hasHierarchy || hierarchies.length > 0;
        units.push(...hierarchies.flatMap((hierarchy) => hierarchy.units?.nodes ?? []));

        if (!pageInfo?.hasNextPage || units.length >= wanted.length) break;

        if (pages >= MAX_HIERARCHY_PAGES) {
          captureException(
            new Error(`Workforce hierarchies span more than ${MAX_HIERARCHY_PAGES} pages`),
          );
          break;
        }

        hierarchiesAfter = pageInfo.endCursor;
      }

      return { hasHierarchy, units: units.map((unit) => toUnit(unit)) };
    },
    async loadUnits() {
      const units = [];
      let variables = {};
      let hierarchiesAfter = null;

      for (let pages = 1; ; pages += 1) {
        // eslint-disable-next-line no-await-in-loop
        const { data } = await this.$apollo.query({
          query: getWorkforceHierarchiesQuery,
          variables,
          fetchPolicy: fetchPolicies.NETWORK_ONLY,
        });
        const { workforceHierarchies } = data;
        const hierarchies = workforceHierarchies?.nodes ?? [];
        const cursors = (workforceHierarchies?.edges ?? []).map(({ cursor }) => cursor);
        const pageAfter = hierarchiesAfter;
        const pageInfo = workforceHierarchies?.pageInfo;
        // A page whose cursor did not advance repeats the one before, so its units are already listed.
        if (pages > 1 && pageInfo?.endCursor === hierarchiesAfter) break;

        // eslint-disable-next-line no-await-in-loop
        const perHierarchy = await Promise.all(
          hierarchies.map((hierarchy, index) =>
            this.loadAllUnits(hierarchy, index > 0 ? cursors[index - 1] : pageAfter),
          ),
        );
        units.push(...perHierarchy.flat());

        if (!pageInfo?.hasNextPage || this.isUnmounting) break;

        if (pages >= MAX_HIERARCHY_PAGES) {
          captureException(
            new Error(`Workforce hierarchies span more than ${MAX_HIERARCHY_PAGES} pages`),
          );
          break;
        }

        hierarchiesAfter = pageInfo.endCursor;
        variables = { hierarchiesAfter };
      }

      return units.map((unit) => toUnit(unit));
    },
    // Each hierarchy has its own unit cursor, so its later pages are requested for it alone:
    // `first: 1` after the cursor of the hierarchy before it.
    async loadAllUnits(hierarchy, hierarchiesAfter) {
      const { nodes } = hierarchy.units;
      let { pageInfo } = hierarchy.units;
      const units = [...nodes];

      for (let pages = 1; pageInfo.hasNextPage && !this.isUnmounting; pages += 1) {
        if (pages >= MAX_UNIT_PAGES) {
          captureException(new Error(`Workforce hierarchy ${hierarchy.id} has too many units`));
          break;
        }

        // eslint-disable-next-line no-await-in-loop
        const { data } = await this.$apollo.query({
          query: getWorkforceHierarchiesQuery,
          variables: { hierarchiesFirst: 1, hierarchiesAfter, unitsAfter: pageInfo.endCursor },
          fetchPolicy: fetchPolicies.NETWORK_ONLY,
        });
        const [node] = data.workforceHierarchies?.nodes ?? [];
        if (node?.id !== hierarchy.id) break;

        // A cursor that does not advance would repeat the same page forever.
        if (node.units.pageInfo.endCursor === pageInfo.endCursor) break;

        units.push(...node.units.nodes);
        pageInfo = node.units.pageInfo;
      }

      return units;
    },
  },
};
</script>

<template>
  <workforce-unit-picker
    v-if="isShown"
    :items="units"
    :value="value"
    :loading="isLoading"
    data-testid="workforce-unit-filter"
    @input="$emit('input', $event)"
  />
</template>
