<script>
import { joinPaths } from '@gitlab/frontend-utils';
import {
  GlAlert,
  GlButton,
  GlKeysetPagination,
  GlSearchBoxByClick,
  GlSkeletonLoader,
} from '@gitlab/ui';
import { isEqual, isNil, omit, omitBy } from 'lodash-es';
import { fetchPolicies } from '~/lib/graphql';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { InternalEvents } from '~/tracking';
import { s__ } from '~/locale';
import { getPageParams } from '~/packages_and_registries/shared/utils';
import DetailLayout from '~/vue_shared/components/detail_layout.vue';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import NotFound from '../../components/not_found.vue';
import {
  GRAPHQL_PAGE_SIZE,
  REPOSITORY_EDIT_ROUTE_NAME,
  REPOSITORY_FORMAT_RPM,
  REPOSITORY_KIND_HOSTED,
  REPOSITORY_KIND_VIRTUAL,
  REPOSITORY_PERMISSION_UPDATE_REPOSITORY,
  SETUP_INSTRUCTIONS_TITLE,
  SIGNING_KEY_ROTATION_REMOVE,
  SIGNING_KEY_ROTATION_SWAP,
} from '../../constants';
import getRegistryPermissionsQuery from '../../graphql/queries/get_registry_permissions.query.graphql';
import getRepositoryDetailQuery from '../../graphql/queries/get_repository_detail.query.graphql';
import getRepositoryImagesQuery from '../../graphql/queries/get_repository_images.query.graphql';
import getRepositoryPackagesQuery from '../../graphql/queries/get_repository_packages.query.graphql';
import getSearchedRepositoryPackagesQuery from '../../graphql/queries/get_searched_repository_packages.query.graphql';
import getRepositoryStatisticsQuery from '../../graphql/queries/get_repository_statistics.query.graphql';
import getRepositoryUpstreamRepositoriesQuery from '../../graphql/queries/get_repository_upstream_repositories.query.graphql';
import { canChangeSigningKeys, permissionAllows } from '../../graphql/utils/permissions';
import {
  buildRepositoryClientUrl,
  isContainerFormat,
  isRotatingSigningKey,
  repositorySigningKey,
} from '../../utils';
import {
  SEARCH_QUERY_KEY,
  invalidSearchMessage,
  isValidSearch,
  normalizeSearch,
  toSearch,
} from '../versions/list_filters';
import AccessSidePanel from './access/access_side_panel.vue';
import ArtifactsNoMatchState from './artifacts_no_match_state.vue';
import ArtifactsSection from './artifacts_section.vue';
import RepositoryActions from './repository_actions.vue';
import RepositoryHeading from './repository_heading.vue';
import RepositorySidebar from './repository_sidebar.vue';
import SigningKeyRotationActionModal from './signing_key_rotation_action_modal.vue';
import SigningKeyRotationDrawer from './signing_key_rotation_drawer.vue';
import SigningKeySection from './signing_key_section.vue';
import SetupDrawer from './setup_instructions/setup_drawer.vue';
import UpstreamRepositoriesEmptyState from './upstream_repositories_empty_state.vue';
import UpstreamRepositoriesTable from './upstream_repositories_table.vue';

const CURSOR_QUERY_KEYS = ['after', 'before'];

export default {
  name: 'ArtifactRegistryRepositoryDetail',
  components: {
    AccessSidePanel,
    ArtifactsNoMatchState,
    ArtifactsSection,
    DetailLayout,
    GlAlert,
    GlButton,
    GlKeysetPagination,
    GlSearchBoxByClick,
    GlSkeletonLoader,
    NotFound,
    RepositoryActions,
    RepositoryHeading,
    RepositorySidebar,
    SetupDrawer,
    SigningKeyRotationActionModal,
    SigningKeyRotationDrawer,
    SigningKeySection,
    UpstreamRepositoriesEmptyState,
    UpstreamRepositoriesTable,
  },
  mixins: [InternalEvents.mixin(), glFeatureFlagsMixin()],
  inject: {
    organizationGid: { from: 'organizationGid' },
    slug: { from: 'slug' },
    clientBaseUrl: { from: 'clientBaseUrl' },
    isRegistryReadOnly: { default: false },
  },
  data() {
    return {
      repository: undefined,
      hasError: false,
      artifactConnection: undefined,
      hasArtifactConnectionError: false,
      upstreamRepositories: undefined,
      hasUpstreamRepositoriesError: false,
      statisticsCount: null,
      hasStatisticsError: false,
      isStatisticsAlertDismissed: false,
      showSetupDrawer: false,
      showAccessPanel: false,
      showRotationDrawer: false,
      rotationAction: null,
      registry: undefined,
      searchInput: '',
      searchError: null,
    };
  },
  apollo: {
    repository: {
      query: getRepositoryDetailQuery,
      fetchPolicy: fetchPolicies.CACHE_AND_NETWORK,
      // Without this, vue-apollo holds the cached repository back until the background read
      // returns, so a revisit falls to the skeleton instead of rendering from cache at once.
      notifyOnNetworkStatusChange: true,
      variables() {
        return { organizationId: this.organizationGid, name: this.repositoryName };
      },
      update: ({ organization }) => organization?.artifactCentralRepository ?? null,
      // The query re-runs whenever its variables change, so each result has to speak for
      // itself: a read that succeeds after one that failed must clear the flag, or the
      // alert outlives the error it reported. `result` fires for failures too, so it
      // reads the error rather than assuming success.
      result({ error }) {
        this.hasError = Boolean(error);
      },
      error() {
        this.hasError = true;
      },
    },
    artifactConnection: {
      query() {
        return this.artifactConnectionQuery;
      },
      fetchPolicy: fetchPolicies.CACHE_AND_NETWORK,
      variables() {
        return {
          organizationId: this.organizationGid,
          name: this.repositoryName,
          first: GRAPHQL_PAGE_SIZE,
          ...this.pageParams,
          ...(this.search && { search: this.search }),
        };
      },
      skip() {
        return !this.isPopulated || this.isVirtual;
      },
      update({ organization }) {
        const repository = organization?.artifactCentralRepository;

        return (this.readsImages ? repository?.images : repository?.packages) ?? null;
      },
      result({ error }) {
        this.hasArtifactConnectionError = Boolean(error);
      },
      error(error) {
        this.hasArtifactConnectionError = true;
        if (this.search) Sentry.captureException(error);
      },
    },
    upstreamRepositories: {
      query: getRepositoryUpstreamRepositoriesQuery,
      fetchPolicy: fetchPolicies.CACHE_AND_NETWORK,
      variables() {
        return { organizationId: this.organizationGid, name: this.repositoryName };
      },
      skip() {
        return !this.isPopulated || !this.isVirtual;
      },
      update({ organization }) {
        return organization?.artifactCentralRepository?.upstreamRepositories ?? null;
      },
      result({ error }) {
        this.hasUpstreamRepositoriesError = Boolean(error);
      },
      error() {
        this.hasUpstreamRepositoriesError = true;
      },
    },
    registry: {
      query: getRegistryPermissionsQuery,
      variables() {
        return { organizationId: this.organizationGid };
      },
      skip() {
        return !this.signingKey || !this.canUpdate;
      },
      update: ({ organization }) => organization?.artifactCentral ?? null,
      error() {
        this.registry = null;
      },
    },
    // A separate read, so the slower live count does not hold back the detail read or the table.
    statisticsCount: {
      query: getRepositoryStatisticsQuery,
      fetchPolicy: fetchPolicies.CACHE_AND_NETWORK,
      notifyOnNetworkStatusChange: true,
      variables() {
        return { organizationId: this.organizationGid, name: this.repositoryName };
      },
      skip() {
        return !this.isHosted;
      },
      update({ organization }) {
        const statistics = organization?.artifactCentralRepository?.statistics;

        return (this.readsImages ? statistics?.imagesCount : statistics?.packagesCount) ?? null;
      },
      result({ error }) {
        this.hasStatisticsError = Boolean(error);
      },
      error(error) {
        this.hasStatisticsError = true;
        this.isStatisticsAlertDismissed = false;
        Sentry.captureException(error);
      },
    },
  },
  computed: {
    repositoryName() {
      return this.$route.params.id;
    },
    isLoading() {
      return this.$apollo.queries.repository.loading;
    },
    // The skeleton is for the first read only. A revisit has the cached repository already,
    // so it re-reads in the background rather than dropping the page back to a skeleton.
    isInitialLoad() {
      return this.isLoading && this.repository === undefined;
    },
    readsImages() {
      return isContainerFormat(this.repository?.format);
    },
    // A server without the search argument refuses any document that names it.
    artifactConnectionQuery() {
      if (this.readsImages) return getRepositoryImagesQuery;

      return this.search ? getSearchedRepositoryPackagesQuery : getRepositoryPackagesQuery;
    },
    isLoadingArtifacts() {
      if (this.hasArtifactConnectionError) return false;

      return (
        this.$apollo.queries.artifactConnection.loading || this.artifactConnection === undefined
      );
    },
    artifacts() {
      return this.artifactConnection?.nodes ?? [];
    },
    pageInfo() {
      return this.artifactConnection?.pageInfo ?? {};
    },
    pageParams() {
      return getPageParams(this.$route.query, GRAPHQL_PAGE_SIZE);
    },
    isSearchable() {
      return this.repository?.format === REPOSITORY_FORMAT_RPM;
    },
    // The service refuses a search on any other format, or an invalid one.
    search() {
      return this.isSearchable ? toSearch(this.$route.query[SEARCH_QUERY_KEY]) : null;
    },
    hasNoSearchMatch() {
      return (
        Boolean(this.search) &&
        !this.isLoadingArtifacts &&
        !this.hasArtifactConnectionError &&
        this.artifacts.length === 0
      );
    },
    isVirtual() {
      return this.repository?.kind === REPOSITORY_KIND_VIRTUAL;
    },
    isHosted() {
      return this.repository?.kind === REPOSITORY_KIND_HOSTED;
    },
    upstreamRows() {
      return this.upstreamRepositories ?? [];
    },
    upstreamRepositoriesUnavailable() {
      return this.hasUpstreamRepositoriesError || this.upstreamRepositories === null;
    },
    upstreamRepositoriesMessage() {
      return this.hasUpstreamRepositoriesError
        ? this.$options.i18n.unavailable
        : s__('ArtifactRegistry|Failed to load upstream repositories.');
    },
    isLoadingUpstreamRepositories() {
      if (this.upstreamRepositoriesUnavailable) return false;

      return (
        this.$apollo.queries.upstreamRepositories.loading || this.upstreamRepositories === undefined
      );
    },
    hostedArtifactsCount() {
      if (!this.isHosted || this.hasStatisticsError) return null;

      return this.statisticsCount;
    },
    upstreamRepositoriesCount() {
      if (!this.isVirtual) return null;
      if (this.isLoadingUpstreamRepositories || this.upstreamRepositoriesUnavailable) return null;

      return this.upstreamRepositories?.length ?? null;
    },
    isLoadingMainContent() {
      return this.isVirtual ? this.isLoadingUpstreamRepositories : this.isLoadingArtifacts;
    },
    hasMainContentError() {
      return this.isVirtual
        ? this.upstreamRepositoriesUnavailable
        : this.hasArtifactConnectionError;
    },
    isAwaitingMainContent() {
      if (this.hasMainContentError) return false;

      return (this.isVirtual ? this.upstreamRepositories : this.artifactConnection) === undefined;
    },
    hasNoMainContent() {
      if (this.search) return false;

      const rows = this.isVirtual ? this.upstreamRows : this.artifacts;

      return !this.isLoadingMainContent && !this.hasMainContentError && rows.length === 0;
    },
    isNotFound() {
      if (this.repository === null) return true;
      if (this.isVirtual) return false;

      return this.artifactConnection === null && !this.hasArtifactConnectionError;
    },
    isPopulated() {
      return Boolean(this.repository);
    },
    showStatisticsAlert() {
      return this.rendersRepository && this.hasStatisticsError && !this.isStatisticsAlertDismissed;
    },
    statisticsAlertMessage() {
      return this.readsImages
        ? s__('ArtifactRegistry|Failed to fetch images count. Please reload the page to try again.')
        : s__(
            'ArtifactRegistry|Failed to fetch packages count. Please reload the page to try again.',
          );
    },
    rendersRepository() {
      return this.isPopulated && !this.isInitialLoad && !this.hasError && !this.isNotFound;
    },
    permissions() {
      return this.isLoading ? undefined : this.repository?.userPermissions;
    },
    canUpdate() {
      return (
        !this.isRegistryReadOnly &&
        permissionAllows(this.permissions, REPOSITORY_PERMISSION_UPDATE_REPOSITORY)
      );
    },
    // Every page announces the same sentence, and a live region stays silent on a message
    // identical to the one it holds. The loading pass a cursor change already causes is
    // what separates one page's announcement from the next.
    artifactsMessage() {
      if (this.hasArtifactConnectionError) return s__('ArtifactRegistry|Failed to load artifacts.');
      if (this.isLoadingArtifacts) return s__('ArtifactRegistry|Loading artifacts.');
      if (this.hasNoSearchMatch) return s__('ArtifactRegistry|No packages match your search.');

      return s__('ArtifactRegistry|Artifact list updated.');
    },
    editRoute() {
      return { name: REPOSITORY_EDIT_ROUTE_NAME, params: { id: this.repository.name } };
    },
    clientUrl() {
      return buildRepositoryClientUrl({
        clientBaseUrl: this.clientBaseUrl,
        slug: this.slug,
        format: this.repository.format,
        name: this.repository.name,
      });
    },
    signingKey() {
      if (!this.repository) return null;

      const signingKey = repositorySigningKey(this.repository, this.glFeatures);

      if (!signingKey) return null;

      return {
        settings: signingKey.settings,
        keyUrl: this.clientUrl ? joinPaths(this.clientUrl, signingKey.keyPath) : null,
      };
    },
    canManageSigningKeys() {
      return (
        Boolean(this.signingKey) &&
        this.canUpdate &&
        canChangeSigningKeys(this.registry?.userPermissions, {
          isRegistryReadOnly: this.isRegistryReadOnly,
        })
      );
    },
    isRotatingSigningKey() {
      return isRotatingSigningKey(this.signingKey?.settings);
    },
    canRotateSigningKey() {
      return this.canManageSigningKeys && !this.isRotatingSigningKey;
    },
    canManageRotation() {
      return this.canManageSigningKeys && this.isRotatingSigningKey;
    },
    showSetupInstructions() {
      if (!this.clientUrl || this.isAwaitingMainContent) return false;

      return !this.hasNoMainContent;
    },
  },
  watch: {
    search: {
      handler(search) {
        this.searchInput = search ?? '';
        this.searchError = null;
      },
      immediate: true,
    },
  },
  methods: {
    openAccessPanel() {
      if (this.showAccessPanel) {
        this.$nextTick(() => this.$refs.accessPanel.focus());
      } else {
        this.showAccessPanel = true;
        this.trackEvent('open_artifact_registry_manage_access');
      }
    },
    openRotationDrawer() {
      this.showRotationDrawer = true;
    },
    closeRotationDrawer() {
      this.showRotationDrawer = false;
    },
    openRotationAction(action) {
      this.rotationAction = action;
    },
    focusActionsToggle() {
      this.$refs.repositoryActions?.focusToggle();
    },
    closeAccessPanel() {
      this.showAccessPanel = false;
      this.$refs.repositoryActions.focusToggle();
    },
    refetchRepository() {
      // A failed read already shows through the query's `error` hook.
      this.$apollo.queries.repository.refetch().catch(() => {});
    },
    pageTo({ before, after }) {
      this.$router.push({ query: { ...this.$route.query, before, after } });
    },
    pushSearchQuery(search) {
      const query = omitBy(
        { ...omit(this.$route.query, CURSOR_QUERY_KEYS), [SEARCH_QUERY_KEY]: search },
        isNil,
      );

      if (!isEqual(query, this.$route.query)) this.$router.push({ query });
    },
    applySearch(text) {
      const search = normalizeSearch(text ?? '');

      if (!search) {
        this.clearSearch();
        return;
      }

      if (!isValidSearch(search)) {
        this.searchError = invalidSearchMessage();
        return;
      }

      this.searchError = null;
      this.pushSearchQuery(search);
    },
    clearSearch() {
      this.searchError = null;
      if (isNil(this.$route.query[SEARCH_QUERY_KEY])) return;

      this.pushSearchQuery(null);
    },
    clearSearchFromNoMatch() {
      this.clearSearch();
      this.$refs.searchBox.$el.querySelector('input')?.focus();
    },
    onSearchInput() {
      this.searchError = null;
    },
  },
  SIGNING_KEY_ROTATION_SWAP,
  SIGNING_KEY_ROTATION_REMOVE,
  i18n: {
    unavailable: s__('ArtifactRegistry|The Artifact Central service is unavailable.'),
    setupInstructions: SETUP_INSTRUCTIONS_TITLE,
  },
};
</script>

<template>
  <div>
    <span
      v-if="isPopulated && !isVirtual"
      class="gl-sr-only"
      aria-live="polite"
      aria-atomic="true"
      data-testid="artifacts-announcement"
      >{{ artifactsMessage }}</span
    >

    <detail-layout :loading="isInitialLoad">
      <template #loading>
        <gl-skeleton-loader :lines="2" :width="500" />
      </template>

      <template #heading-wrapper>
        <div class="gl-min-w-0 gl-grow">
          <repository-heading v-if="rendersRepository" :repository="repository" />
        </div>
      </template>

      <template v-if="rendersRepository" #actions>
        <gl-button
          v-if="showSetupInstructions"
          data-testid="setup-instructions"
          @click="showSetupDrawer = true"
        >
          {{ $options.i18n.setupInstructions }}
        </gl-button>

        <gl-button v-if="canUpdate" :to="editRoute" data-testid="edit-repository">
          {{ __('Edit') }}
        </gl-button>

        <repository-actions
          ref="repositoryActions"
          :repository="repository"
          :permissions="permissions"
          :can-rotate-signing-key="canRotateSigningKey"
          :can-manage-rotation="canManageRotation"
          @manage-access="openAccessPanel"
          @rotate-signing-key="openRotationDrawer"
          @swap-signing-keys="openRotationAction($options.SIGNING_KEY_ROTATION_SWAP)"
          @remove-secondary-key="openRotationAction($options.SIGNING_KEY_ROTATION_REMOVE)"
        />

        <setup-drawer
          :open="showSetupDrawer"
          :name="repository.name"
          :format="repository.format"
          :kind="repository.kind"
          @close="showSetupDrawer = false"
        />

        <access-side-panel
          ref="accessPanel"
          :open="showAccessPanel"
          :repository-id="repository.id"
          :repository-name="repository.name"
          :permissions="permissions"
          @close="closeAccessPanel"
          @own-role-changed="refetchRepository"
        />

        <signing-key-rotation-drawer
          v-if="signingKey"
          :open="showRotationDrawer"
          :repository="repository"
          :current-key-id="signingKey.settings.signingKeyId"
          @close="closeRotationDrawer"
          @started="closeRotationDrawer"
        />

        <signing-key-rotation-action-modal
          v-if="signingKey"
          v-model="rotationAction"
          :repository="repository"
          :settings="signingKey.settings"
          @hidden="focusActionsToggle"
        />
      </template>

      <template v-if="rendersRepository && (repository.description || signingKey)" #description>
        <p v-if="repository.description" class="gl-mb-0" data-testid="repository-description">
          {{ repository.description }}
        </p>
        <signing-key-section
          v-if="signingKey"
          v-bind="signingKey"
          :class="{ 'gl-mt-2': repository.description }"
        />
      </template>

      <gl-alert
        v-if="showStatisticsAlert"
        variant="warning"
        class="gl-mb-5"
        data-testid="statistics-error"
        @dismiss="isStatisticsAlertDismissed = true"
      >
        {{ statisticsAlertMessage }}
      </gl-alert>

      <gl-alert v-if="hasError" variant="danger" :dismissible="false">
        {{ $options.i18n.unavailable }}
      </gl-alert>

      <not-found v-else-if="isNotFound" />

      <template v-else-if="rendersRepository && isVirtual">
        <gl-skeleton-loader
          v-if="isLoadingUpstreamRepositories"
          :lines="3"
          data-testid="upstream-repositories-skeleton"
        />

        <gl-alert
          v-else-if="upstreamRepositoriesUnavailable"
          variant="danger"
          :dismissible="false"
          data-testid="upstream-repositories-error"
        >
          {{ upstreamRepositoriesMessage }}
        </gl-alert>

        <upstream-repositories-empty-state v-else-if="hasNoMainContent">
          <template v-if="canUpdate" #actions>
            <gl-button :to="editRoute" variant="confirm" data-testid="add-upstream-repository">
              {{ s__('ArtifactRegistry|Add repository') }}
            </gl-button>
          </template>
        </upstream-repositories-empty-state>

        <upstream-repositories-table
          v-else
          :upstream-repositories="upstreamRows"
          :repository="repository"
          :permissions="permissions"
        />
      </template>

      <template v-else-if="rendersRepository">
        <div
          v-if="isSearchable"
          class="gl-border-t gl-border-b gl-bg-subtle gl-p-5"
          data-testid="package-search"
        >
          <gl-search-box-by-click
            ref="searchBox"
            v-model="searchInput"
            :placeholder="__('Filter results…')"
            :clear-button-title="__('Clear search')"
            @input="onSearchInput"
            @submit="applySearch"
            @clear="clearSearch"
          />
          <p
            v-if="searchError"
            role="alert"
            class="gl-mb-0 gl-mt-2 gl-text-danger"
            data-testid="package-search-error"
          >
            {{ searchError }}
          </p>
        </div>

        <artifacts-no-match-state v-if="hasNoSearchMatch" @clear-search="clearSearchFromNoMatch" />

        <artifacts-section
          v-else
          :name="repository.name"
          :format="repository.format"
          :kind="repository.kind"
          :artifacts="artifacts"
          :loading="isLoadingArtifacts"
          :has-error="hasArtifactConnectionError"
          :permissions="permissions"
          :connection-query="artifactConnectionQuery"
        />

        <div class="gl-mt-3 gl-flex gl-justify-center">
          <gl-keyset-pagination
            v-bind="pageInfo"
            @prev="pageTo({ before: $event })"
            @next="pageTo({ after: $event })"
          />
        </div>
      </template>

      <template v-if="rendersRepository" #sidebar>
        <repository-sidebar
          :repository="repository"
          :permissions="permissions"
          :hide-stats="isAwaitingMainContent || hasNoMainContent"
          :upstream-repositories-count="upstreamRepositoriesCount"
          :hosted-artifacts-count="hostedArtifactsCount"
        />
      </template>
    </detail-layout>
  </div>
</template>
