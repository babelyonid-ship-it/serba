<script>
import { GlEmptyState } from '@gitlab/ui';
import { debounce } from 'lodash-es';
import { s__ } from '~/locale';
import { createAlert } from '~/alert';
import { DEFAULT_DEBOUNCE_AND_THROTTLE_MS } from '~/lib/utils/constants';
import { exploreCatalogIndexPath } from '~/lib/utils/path_helpers/explore';
import CiResourceDetails from '../details/ci_resource_details.vue';
import CiResourceHeader from '../details/ci_resource_header.vue';
import getCiCatalogBundledResourceDetails from '../../graphql/queries/get_ci_catalog_bundled_resource_details.query.graphql';
import getCiCatalogBundledResourceVersions from '../../graphql/queries/get_ci_catalog_bundled_resource_versions.query.graphql';
import { TAB_NAME, VERIFICATION_LEVEL_GITLAB_MAINTAINED } from '../../constants';
import { toVersionItem } from '../../utils';

export default {
  name: 'CiBundledResourceDetailsPage',
  components: {
    CiResourceDetails,
    CiResourceHeader,
    GlEmptyState,
  },
  // Bundles are looked up by this instance's FQDN, as component includes are.
  inject: ['bundledServerFqdn'],
  data() {
    return {
      bundledResource: null,
      versionList: [],
      selectedVersion: this.$route.query.version || null,
      searchTerm: '',
      hasError: false,
    };
  },
  apollo: {
    bundledResource: {
      query: getCiCatalogBundledResourceDetails,
      variables() {
        return {
          serverFqdn: this.bundledServerFqdn,
          fullPath: this.fullPath,
          version: this.selectedVersion,
        };
      },
      update(data) {
        return data?.ciCatalogBundledResource || null;
      },
      error(e) {
        this.hasError = true;
        createAlert({ message: e.message });
      },
    },
    versionList: {
      query: getCiCatalogBundledResourceVersions,
      variables() {
        return {
          serverFqdn: this.bundledServerFqdn,
          fullPath: this.fullPath,
          search: this.searchTerm,
        };
      },
      update(data) {
        return (data?.ciCatalogBundledResource?.versions?.nodes || []).map((version) =>
          toVersionItem(version),
        );
      },
      error() {
        createAlert({ message: s__('CiCatalog|Failed to load resource versions') });
      },
    },
  },
  computed: {
    exploreCatalogIndexPath() {
      return exploreCatalogIndexPath({ tab: TAB_NAME.gitlabMaintained });
    },
    fullPath() {
      return this.$route.params.id;
    },
    isLoadingData() {
      return this.$apollo.queries.bundledResource.loading;
    },
    isSearchingVersions() {
      return this.$apollo.queries.versionList.loading;
    },
    // The server matches `?version=` loosely (for example `1.1.0` finds `v1.1.0`), so the
    // version the details query returns is the one shown and selected.
    currentVersion() {
      return this.bundledResource?.versions?.nodes[0] || null;
    },
    isNotFound() {
      return this.hasError || (!this.isLoadingData && !this.currentVersion);
    },
    resource() {
      if (!this.bundledResource) return {};

      const { id, name, description, fullPath } = this.bundledResource;

      return {
        id,
        name,
        description,
        webPath: fullPath,
        verificationLevel: VERIFICATION_LEVEL_GITLAB_MAINTAINED,
        versions: { nodes: this.currentVersion ? [this.currentVersion] : [] },
      };
    },
    versions() {
      if (!this.currentVersion || this.searchTerm) return this.versionList;
      if (this.versionList.some(({ value }) => value === this.currentVersion.id)) {
        return this.versionList;
      }

      return [...this.versionList, toVersionItem(this.currentVersion)];
    },
    latestVersionName() {
      return this.bundledResource?.latestVersionName || null;
    },
    initialVersionId() {
      return this.currentVersion?.id || null;
    },
    components() {
      return this.currentVersion?.components?.nodes || [];
    },
    readmeHtml() {
      return this.currentVersion?.readmeHtml || null;
    },
  },
  created() {
    this.debouncedSearch = debounce((searchTerm) => {
      this.searchTerm = searchTerm;
    }, DEFAULT_DEBOUNCE_AND_THROTTLE_MS);
  },
  beforeUnmount() {
    this.debouncedSearch?.cancel();
  },
  methods: {
    onVersionSearch(searchTerm) {
      this.debouncedSearch(searchTerm);
    },
  },
};
</script>
<template>
  <gl-empty-state
    v-if="isNotFound"
    :title="s__('CiCatalog|No component available')"
    :description="
      s__('CiCatalog|Component ID not found, or you do not have permission to access component.')
    "
    :primary-button-text="s__('CiCatalog|Back to the CI/CD Catalog')"
    :primary-button-link="exploreCatalogIndexPath"
  />
  <div v-else>
    <ci-resource-header
      :is-loading-data="isLoadingData"
      :is-searching-versions="isSearchingVersions"
      :resource="resource"
      :versions="versions"
      :initial-version-id="initialVersionId"
      :latest-version-name="latestVersionName"
      is-bundled
      @version-selected="selectedVersion = $event"
      @version-search="onVersionSearch"
    />
    <p
      v-if="!isLoadingData"
      class="gl-my-4 gl-text-subtle"
      data-testid="gitlab-maintained-help-text"
    >
      {{
        s__(
          "CiCatalog|Components created and maintained by GitLab, available to everyone in your organization. These are your organization's trusted components.",
        )
      }}
    </p>
    <ci-resource-details
      v-if="!isLoadingData"
      :components="components"
      :readme-html="readmeHtml"
      :show-usage-count="false"
    />
  </div>
</template>
