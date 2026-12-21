<script>
import { GlAlert, GlSkeletonLoader, GlToastMixin } from '@gitlab/ui';
import { omit } from 'lodash-es';
import { createAlert } from '~/alert';
import { fetchPolicies } from '~/lib/graphql';
import { s__ } from '~/locale';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import {
  REPOSITORY_FORMAT_DOCKER,
  REPOSITORY_FORMAT_MAVEN,
  REPOSITORY_FORMAT_NPM,
  REPOSITORY_FORMAT_OCI,
  REPOSITORY_KIND_HOSTED,
  REPOSITORY_PERMISSION_DELETE_ARTIFACT,
  VERSION_LIST_FAMILY_CONTAINERS,
  VERSION_LIST_FAMILY_PACKAGES,
} from '../../constants';
import bulkDeleteManifestsMutation from '../../graphql/mutations/bulk_delete_manifests.mutation.graphql';
import bulkDeleteVersionsMutation from '../../graphql/mutations/bulk_delete_versions.mutation.graphql';
import getArtifactManifestSelectionQuery from '../../graphql/queries/get_artifact_manifest_selection.query.graphql';
import getArtifactMatchingManifestsCountQuery from '../../graphql/queries/get_artifact_matching_manifests_count.query.graphql';
import getArtifactMatchingVersionsCountQuery from '../../graphql/queries/get_artifact_matching_versions_count.query.graphql';
import getArtifactVersionSelectionQuery from '../../graphql/queries/get_artifact_version_selection.query.graphql';
import { permissionAllows } from '../../graphql/utils/permissions';
import { isContainerFormat, versionListFamily } from '../../utils';
import {
  BULK_DELETE_MODAL_ID,
  SELECTION_TYPE_MATCHING,
  bulkDeleteIds,
  clearSelection,
  emptySelection,
  isStaleSelectionRead,
  predictsSkippedManifests,
  queryChangeClearsSelection,
  readsMatchingCount,
  resolveSelectionRead,
  selectionReadFailedMessage,
  settleBulkDelete,
  startSelectionRead,
  toggleAllRows,
  toggleRow,
} from './bulk_delete';
import BulkDeleteModal from './bulk_delete_modal.vue';
import ManifestsTable from './manifests_table.vue';
import SelectionBar from './selection_bar.vue';
import VersionListEmptyState from './version_list_empty_state.vue';
import VersionListNoMatchState from './version_list_no_match_state.vue';
import VersionsTable from './versions_table.vue';

const packageOf = (data) => data?.organization?.artifactCentralRepository?.package;

const imageOf = (data) => data?.organization?.artifactCentralRepository?.image;

// The re-read after a delete expects the batch applied in the request. Artifact Registry runs a Go
// batch in the background and refuses an RPM or Debian one.
const BULK_DELETE_FORMATS = [
  REPOSITORY_FORMAT_MAVEN,
  REPOSITORY_FORMAT_NPM,
  REPOSITORY_FORMAT_DOCKER,
  REPOSITORY_FORMAT_OCI,
];

const BULK_DELETE_OPERATIONS = {
  [VERSION_LIST_FAMILY_PACKAGES]: {
    countQuery: getArtifactMatchingVersionsCountQuery,
    countOf: (data) => packageOf(data)?.matchingVersionsCount,
    selectionQuery: getArtifactVersionSelectionQuery,
    selectionOf: (data) => packageOf(data)?.versionSelection,
    mutation: bulkDeleteVersionsMutation,
    mutationInputOf: ({ name, artifactId, ids }) => ({ name, packageId: artifactId, ids }),
    payloadOf: (data) => data?.bulkDeleteVersions,
  },
  [VERSION_LIST_FAMILY_CONTAINERS]: {
    countQuery: getArtifactMatchingManifestsCountQuery,
    countOf: (data) => imageOf(data)?.matchingManifestsCount,
    selectionQuery: getArtifactManifestSelectionQuery,
    selectionOf: (data) => imageOf(data)?.manifestSelection,
    mutation: bulkDeleteManifestsMutation,
    mutationInputOf: ({ name, artifactId, ids }) => ({ name, imageId: artifactId, ids }),
    payloadOf: (data) => data?.bulkDeleteManifests,
  },
};

export default {
  name: 'ArtifactRegistryVersionsSection',
  components: {
    BulkDeleteModal,
    GlAlert,
    GlSkeletonLoader,
    ManifestsTable,
    SelectionBar,
    VersionListEmptyState,
    VersionListNoMatchState,
    VersionsTable,
  },
  mixins: [GlToastMixin],
  inject: {
    organizationGid: { default: null },
    isRegistryDeleteBlocked: { default: false },
  },
  props: {
    format: {
      type: String,
      required: true,
    },
    artifact: {
      type: Object,
      required: true,
    },
    name: {
      type: String,
      required: true,
    },
    rows: {
      type: Array,
      required: false,
      default: () => [],
    },
    loading: {
      type: Boolean,
      required: false,
      default: false,
    },
    hasError: {
      type: Boolean,
      required: false,
      default: false,
    },
    filtered: {
      type: Boolean,
      required: false,
      default: false,
    },
    hiddenColumns: {
      type: Array,
      required: false,
      default: () => [],
    },
    sort: {
      type: Object,
      required: true,
    },
    permissions: {
      type: Object,
      required: false,
      default: null,
    },
    kind: {
      type: String,
      required: false,
      default: REPOSITORY_KIND_HOSTED,
    },
    // The rendered view's read variables. The selection read sends all of them, and the count read
    // all but the sort.
    readVariables: {
      type: Object,
      required: false,
      default: () => ({}),
    },
    pageInfo: {
      type: Object,
      required: false,
      default: () => ({}),
    },
  },
  emits: ['bulk-delete-settled', 'clear-filters', 'delete-accepted', 'sort-changed'],
  data() {
    return {
      selection: emptySelection(versionListFamily(this.format)),
      matchingCount: null,
      dialogVisible: false,
      deleting: false,
      focusesAfterRead: false,
    };
  },
  apollo: {
    matchingCount: {
      query() {
        return this.bulkDeleteOperations.countQuery;
      },
      fetchPolicy: fetchPolicies.NETWORK_ONLY,
      variables() {
        return {
          organizationId: this.organizationGid,
          name: this.name,
          artifactId: this.artifact.id,
          ...omit(this.readVariables, 'sort'),
        };
      },
      skip() {
        return !this.readsCount;
      },
      update(data) {
        return this.bulkDeleteOperations.countOf(data) ?? null;
      },
      // A failed count only withholds the offer, so it renders no alert.
      error(error) {
        this.matchingCount = null;
        Sentry.captureException(error);
      },
    },
  },
  computed: {
    rendersManifests() {
      return isContainerFormat(this.format);
    },
    family() {
      return versionListFamily(this.format);
    },
    bulkDeleteOperations() {
      return BULK_DELETE_OPERATIONS[this.family];
    },
    canBulkDelete() {
      return (
        BULK_DELETE_FORMATS.includes(this.format) &&
        !this.isRegistryDeleteBlocked &&
        permissionAllows(this.permissions, REPOSITORY_PERMISSION_DELETE_ARTIFACT)
      );
    },
    readsCount() {
      return (
        this.canBulkDelete &&
        readsMatchingCount({ selection: this.selection, rows: this.rows, pageInfo: this.pageInfo })
      );
    },
    // The query keeps its last result while it is skipped or re-reading.
    offerCount() {
      if (!this.readsCount || this.$apollo.queries.matchingCount.loading) return null;

      return this.matchingCount;
    },
    skipsManifests() {
      return predictsSkippedManifests(this.selection);
    },
    isFirstPage() {
      return !this.pageInfo.hasPreviousPage;
    },
    isEmptyMatchingSelection() {
      return (
        this.selection.type === SELECTION_TYPE_MATCHING &&
        !this.selection.selecting &&
        this.selection.entries.length === 0
      );
    },
    // A re-read for a new sort or page keeps the table mounted and marks it busy, so only
    // the first read, which has no rows to keep, stands the skeleton in for the table.
    isFirstRead() {
      return this.loading && !this.rows.length;
    },
    showsNoMatch() {
      return !this.rows.length && this.filtered;
    },
    errorMessage() {
      return this.rendersManifests
        ? s__('ArtifactRegistry|Failed to load manifests.')
        : s__('ArtifactRegistry|Failed to load versions.');
    },
  },
  watch: {
    // A pending post-delete focus survives route changes: the page's own move to another page
    // must keep it, and the `loading` watcher skips focus the user moved elsewhere.
    $route(to, from) {
      if (to.path !== from.path || queryChangeClearsSelection(from.query, to.query)) {
        this.clearSelection();
      }
    },
    // A reused route can change the format under a mounted section, after its route watcher ran,
    // and the family decides whether entries are matched by ID or by digest.
    family(family) {
      this.selection = emptySelection(family, this.selection.generation + 1);
    },
    'selection.entries.length': function closeDialogWhenCleared(length) {
      if (!length) this.dialogVisible = false;
    },
    loading(loading) {
      if (loading || !this.focusesAfterRead) return;

      this.focusesAfterRead = false;
      this.$nextTick(() => {
        const active = document.activeElement;
        // BModal fades out for 150ms while its loading confirm button keeps focus, so treat
        // focus still inside the closing dialog as unclaimed.
        const insideClosingDialog = document.getElementById(BULK_DELETE_MODAL_ID)?.contains(active);
        if (active && active !== document.body && !insideClosingDialog) return;
        this.focusTableRegion();
      });
    },
  },
  methods: {
    clearSelection() {
      this.selection = clearSelection(this.selection);
    },
    // Clear all unmounts the bar it sits in, so focus moves back to the table.
    clearAll() {
      this.clearSelection();
      this.$nextTick(() => this.focusTableRegion());
    },
    onRowDeleteAccepted() {
      this.clearSelection();
      this.$emit('delete-accepted');
    },
    // The bar is gone, so focus moves to what the table region renders first.
    focusTableRegion() {
      const target =
        this.$refs.table?.$el.querySelector('tbody input[type="checkbox"]') ??
        this.$refs.emptyState?.$el.querySelector('a, button') ??
        this.$refs.rowsError?.$el;

      target?.focus();
    },
    toggleRow({ row, checked }) {
      this.selection = toggleRow({ selection: this.selection, rows: this.rows, row, checked });
    },
    toggleAll(checked) {
      this.selection = toggleAllRows({ selection: this.selection, rows: this.rows, checked });
    },
    async selectMatching() {
      this.selection = startSelectionRead(this.selection);
      const { generation } = this.selection;
      const { selectionQuery, selectionOf } = this.bulkDeleteOperations;
      let nodes = null;
      let error;

      try {
        const { data } = await this.$apollo.query({
          query: selectionQuery,
          variables: {
            organizationId: this.organizationGid,
            name: this.name,
            artifactId: this.artifact.id,
            ...this.readVariables,
          },
          fetchPolicy: fetchPolicies.NO_CACHE,
          // Clear and retry while a read is in flight must not coalesce onto the discarded request.
          context: { queryDeduplication: false },
        });
        nodes = selectionOf(data)?.nodes ?? null;
      } catch (readError) {
        error = readError;
      }

      if (isStaleSelectionRead(this.selection, generation)) return;
      if (!nodes) {
        createAlert({
          message: selectionReadFailedMessage(this.family),
          error,
          captureError: Boolean(error),
        });
      }

      this.selection = resolveSelectionRead(this.selection, { generation, nodes });
      // The offer that started the read is gone, which drops focus to the page body. Focus the
      // user moved elsewhere while the read ran stays where it is.
      this.$nextTick(() => {
        if (document.activeElement && document.activeElement !== document.body) return;
        if (!this.$refs.selectionBar?.focusDelete()) this.focusTableRegion();
      });
    },
    async confirmDelete() {
      const { fullPath } = this.$route;
      const { selection } = this;
      const { mutation, mutationInputOf, payloadOf } = this.bulkDeleteOperations;
      let payload;
      let error;

      this.deleting = true;
      try {
        const { data } = await this.$apollo.mutate({
          mutation,
          variables: {
            input: mutationInputOf({
              name: this.name,
              artifactId: this.artifact.id,
              ids: bulkDeleteIds(selection),
            }),
          },
        });
        payload = payloadOf(data);
      } catch (mutationError) {
        error = mutationError;
      } finally {
        this.deleting = false;
      }

      const outcome = settleBulkDelete({ family: selection.family, payload, error });
      if (outcome.alert) createAlert(outcome.alert);
      if (outcome.notice) this.$toast.show(outcome.notice);
      if (!outcome.clearsSelection) return;

      this.clearSelection();
      // A route change while the delete ran starts its own read.
      if (!outcome.rereads || this.$route.fullPath !== fullPath) return;

      this.focusesAfterRead = true;
      this.$emit('bulk-delete-settled', {
        selectionType: selection.type,
        outcomeKnown: outcome.outcomeKnown,
      });
    },
  },
};
</script>

<template>
  <div>
    <selection-bar
      v-if="canBulkDelete"
      ref="selectionBar"
      :family="family"
      :selected-count="selection.entries.length"
      :selecting="selection.selecting"
      :matching-count="offerCount"
      :filtered="filtered"
      :first-page="isFirstPage"
      :announce-empty="isEmptyMatchingSelection"
      @clear="clearAll"
      @delete="dialogVisible = true"
      @select-matching="selectMatching"
    />

    <!-- Only the tables sit flush under the filter band. Without the band, these top margins
         collapse into its bottom margin. -->
    <gl-skeleton-loader v-if="isFirstRead" :lines="3" class="gl-mt-3" />

    <gl-alert
      v-else-if="hasError"
      ref="rowsError"
      variant="danger"
      :dismissible="false"
      tabindex="-1"
      class="gl-mt-3"
      data-testid="versions-error"
    >
      {{ errorMessage }}
    </gl-alert>

    <version-list-no-match-state
      v-else-if="showsNoMatch"
      ref="emptyState"
      :format="format"
      @clear-filters="$emit('clear-filters')"
    />

    <version-list-empty-state
      v-else-if="!rows.length"
      ref="emptyState"
      :format="format"
      :name="name"
    />

    <manifests-table
      v-else-if="rendersManifests"
      ref="table"
      :manifests="rows"
      :format="format"
      :artifact="artifact"
      :name="name"
      :image-id="artifact.id"
      :hidden-columns="hiddenColumns"
      :sort="sort"
      :is-loading="loading"
      :permissions="permissions"
      :selection="canBulkDelete ? selection : null"
      @delete-accepted="onRowDeleteAccepted"
      @sort-changed="$emit('sort-changed', $event)"
      @toggle-all="toggleAll"
      @toggle-row="toggleRow"
    />

    <versions-table
      v-else
      ref="table"
      :versions="rows"
      :format="format"
      :artifact="artifact"
      :name="name"
      :hidden-columns="hiddenColumns"
      :sort="sort"
      :is-loading="loading"
      :permissions="permissions"
      :kind="kind"
      :selection="canBulkDelete ? selection : null"
      @delete-accepted="onRowDeleteAccepted"
      @sort-changed="$emit('sort-changed', $event)"
      @toggle-all="toggleAll"
      @toggle-row="toggleRow"
    />

    <bulk-delete-modal
      v-if="canBulkDelete"
      :key="family"
      v-model="dialogVisible"
      :family="family"
      :count="selection.entries.length"
      :skips-manifests="skipsManifests"
      :loading="deleting"
      @confirm="confirmDelete"
    />
  </div>
</template>
