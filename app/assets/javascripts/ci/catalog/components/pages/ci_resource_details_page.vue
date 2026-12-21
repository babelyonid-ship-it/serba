<script>
import { GlEmptyState } from '@gitlab/ui';
import { debounce } from 'lodash-es';
import { __, s__ } from '~/locale';
import { createAlert } from '~/alert';
import { cleanLeadingSeparator } from '~/lib/utils/url_utility';
import { exploreCatalogIndexPath } from '~/lib/utils/path_helpers/explore';
import CiResourceDetails from 'ee_else_ce/ci/catalog/components/details/ci_resource_details.vue';
import getCiCatalogResourceComponents from '../../graphql/queries/get_ci_catalog_resource_components.query.graphql';
import getCiCatalogResourceReadme from '../../graphql/queries/get_ci_catalog_resource_readme.query.graphql';
import getCatalogCiResourceSharedData from '../../graphql/queries/get_ci_catalog_resource_shared_data.query.graphql';
import getCiCatalogResourceVersions from '../../graphql/queries/get_ci_catalog_resource_versions.query.graphql';
import CiResourceHeader from '../details/ci_resource_header.vue';
import { toVersionItem } from '../../utils';

const SEARCH_DEBOUNCE_MS = 300;

export default {
  name: 'CiResourceDetailsPage',
  components: {
    CiResourceDetails,
    CiResourceHeader,
    GlEmptyState,
  },
  data() {
    return {
      isEmpty: false,
      resourceSharedData: {},
      versions: [],
      initialVersionId: null,
      selectedVersion: null,
      latestVersionName: null,
      searchTerm: '',
      versionComponents: [],
      readmeHtml: null,
    };
  },
  apollo: {
    versions: {
      query: getCiCatalogResourceVersions,
      variables() {
        return {
          fullPath: this.cleanFullPath,
          search: this.searchTerm,
        };
      },
      update(data) {
        const nodes = data?.ciCatalogResource?.versions?.nodes || [];
        const formatted = nodes.map((version) => toVersionItem(version));

        if (formatted.length > 0 && !this.selectedVersion) {
          const versionParam = this.$route.query.version;
          const versionFromUrl = formatted.find((v) => v.text === versionParam);
          const emptyVersion =
            versionParam && !versionFromUrl ? { text: versionParam, value: '0' } : undefined;

          const versionToSelect = versionFromUrl || emptyVersion || formatted[0];

          this.initialVersionId = versionToSelect.value;
          this.selectedVersion = versionToSelect.text;
          this.latestVersionName = formatted[0].text;

          return [...formatted, emptyVersion].filter(Boolean);
        }

        return formatted;
      },
      error() {
        createAlert({ message: s__('CiCatalog|Failed to load resource versions') });
      },
    },
    resourceSharedData: {
      query: getCatalogCiResourceSharedData,
      skip() {
        return this.$apollo.queries.versions?.loading;
      },
      variables() {
        return {
          fullPath: this.cleanFullPath,
          version: this.selectedVersion,
        };
      },
      update(data) {
        return data.ciCatalogResource;
      },
      error(e) {
        this.isEmpty = true;
        createAlert({ message: e.message });
      },
    },
    versionComponents: {
      query: getCiCatalogResourceComponents,
      skip() {
        return this.isLoadingData || this.isEmpty;
      },
      variables() {
        return {
          fullPath: this.cleanFullPath,
          version: this.version,
        };
      },
      update(data) {
        return data?.ciCatalogResource?.versions?.nodes[0]?.components?.nodes || [];
      },
      error() {
        createAlert({
          message: s__("CiCatalogComponent|There was an error fetching this resource's components"),
        });
      },
    },
    readmeHtml: {
      query: getCiCatalogResourceReadme,
      skip() {
        return this.isLoadingData || this.isEmpty;
      },
      variables() {
        return {
          fullPath: this.cleanFullPath,
          version: this.version,
        };
      },
      update(data) {
        return data?.ciCatalogResource?.versions?.nodes[0]?.readmeHtml || null;
      },
      error() {
        createAlert({ message: __("There was a problem loading this project's readme content.") });
      },
    },
  },
  computed: {
    exploreCatalogIndexPath() {
      return exploreCatalogIndexPath();
    },
    cleanFullPath() {
      return cleanLeadingSeparator(this.$route.params.id);
    },
    isLoadingData() {
      return (
        (this.$apollo.queries.versions.loading && !this.versions.length) ||
        this.$apollo.queries.resourceSharedData.loading
      );
    },
    isLoadingComponents() {
      return this.$apollo.queries.versionComponents.loading;
    },
    isLoadingReadme() {
      return this.$apollo.queries.readmeHtml.loading;
    },
    isSearchingVersions() {
      return this.$apollo.queries.versions.loading;
    },
    version() {
      return this.selectedVersion || this.resourceSharedData?.versions?.nodes[0]?.name || '';
    },
  },
  created() {
    this.debouncedSearch = debounce((searchTerm) => {
      this.searchTerm = searchTerm;
    }, SEARCH_DEBOUNCE_MS);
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
  <div v-if="isEmpty" class="gl-flex">
    <gl-empty-state
      :title="s__('CiCatalog|No component available')"
      :description="
        s__('CiCatalog|Component ID not found, or you do not have permission to access component.')
      "
      :primary-button-text="s__('CiCatalog|Back to the CI/CD Catalog')"
      :primary-button-link="exploreCatalogIndexPath"
    />
  </div>
  <div v-else>
    <ci-resource-header
      :is-loading-data="isLoadingData"
      :is-searching-versions="isSearchingVersions"
      :resource="resourceSharedData"
      :versions="versions"
      :initial-version-id="initialVersionId"
      :latest-version-name="latestVersionName"
      @version-selected="selectedVersion = $event"
      @version-search="onVersionSearch"
    />
    <ci-resource-details
      v-if="!isLoadingData"
      :resource-path="cleanFullPath"
      :components="versionComponents"
      :is-loading-components="isLoadingComponents"
      :readme-html="readmeHtml"
      :is-loading-readme="isLoadingReadme"
    />
  </div>
</template>
