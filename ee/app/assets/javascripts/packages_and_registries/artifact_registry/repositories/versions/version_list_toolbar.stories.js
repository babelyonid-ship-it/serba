import VersionListToolbar from './version_list_toolbar.vue';

export default {
  component: VersionListToolbar,
  title: 'ee/packages_and_registries/artifact_registry/repositories/versions/version_list_toolbar',
};

const Template =
  ({ searchable, byArchitecture, architectures = null, filters = {} }) =>
  () => ({
    components: { VersionListToolbar },
    provide: {
      organizationGid: 'gid://gitlab/Organizations::Organization/1',
    },
    data() {
      return {
        searchable,
        byArchitecture,
        architectures,
        filters: {
          moreThanDays: null,
          lessThanDays: null,
          search: null,
          architecture: null,
          ...filters,
        },
        applied: null,
      };
    },
    template: `
      <div>
        <version-list-toolbar
          :filters="filters"
          :searchable="searchable"
          :by-architecture="byArchitecture"
          :architectures="architectures"
          @apply-filters="applied = $event"
        />
        <pre v-if="applied" class="gl-mt-5" data-testid="applied-filters">{{ applied }}</pre>
      </div>`,
  });

export const Versions = Template({ searchable: true });

export const Manifests = Template({ searchable: false });

export const VersionsWithAppliedFilters = Template({
  searchable: true,
  filters: { moreThanDays: 30, lessThanDays: 90, search: 'rc' },
});

export const RpmVersions = Template({
  byArchitecture: true,
  architectures: ['aarch64', 'noarch', 'x86_64'],
});

export const RpmVersionsWithAppliedArchitecture = Template({
  byArchitecture: true,
  architectures: ['aarch64', 'noarch', 'x86_64'],
  filters: { architecture: 'x86_64' },
});
