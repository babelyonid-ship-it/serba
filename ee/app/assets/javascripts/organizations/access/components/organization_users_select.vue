<script>
import { GlAlert, GlAvatar, GlCollapsibleListbox } from '@gitlab/ui';
import { DEFAULT_DEBOUNCE_AND_THROTTLE_MS } from '~/lib/utils/constants';
import { isOnlySearchTooBroadError } from '~/graphql_shared/utils';
import { s__, sprintf } from '~/locale';
import searchOrganizationUsers from '../graphql/queries/search_organization_users.query.graphql';

const MAX_RESULTS = 20;

export default {
  name: 'OrganizationAccessUsersSelect',
  components: { GlAlert, GlAvatar, GlCollapsibleListbox },
  inject: ['organizationGid'],
  props: {
    toggleId: {
      type: String,
      required: true,
    },
  },
  emits: ['input'],
  data() {
    return {
      search: '',
      organizationUsers: [],
      selectedIds: [],
      // Kept so a selected user stays listed and named after a new search.
      selectedUsers: {},
      hasError: false,
      isSearchTooBroad: false,
    };
  },
  apollo: {
    organizationUsers: {
      query: searchOrganizationUsers,
      variables() {
        return {
          organizationId: this.organizationGid,
          search: this.search || null,
          first: MAX_RESULTS,
        };
      },
      debounce: DEFAULT_DEBOUNCE_AND_THROTTLE_MS,
      update({ organization }) {
        this.hasError = false;
        this.isSearchTooBroad = false;

        return (organization?.organizationUsers?.nodes ?? [])
          .map((node) => node?.user)
          .filter(Boolean);
      },
      error(error) {
        this.organizationUsers = [];
        this.hasError = true;
        this.isSearchTooBroad = isOnlySearchTooBroadError(error);
      },
    },
  },
  computed: {
    isSearching() {
      return this.$apollo.queries.organizationUsers.loading;
    },
    items() {
      const found = new Set(this.organizationUsers.map(({ id }) => id));
      const selected = this.selectedIds
        .filter((id) => !found.has(id))
        .map((id) => this.selectedUsers[id]);

      return [...selected, ...this.organizationUsers].map((user) => ({
        value: user.id,
        text: user.name,
        user,
      }));
    },
    toggleText() {
      const names = this.selectedIds.map((id) => this.selectedUsers[id].name);

      if (!names.length) return s__('OrganizationAccess|Select members');
      if (names.length <= 2) return names.join(', ');

      return sprintf(s__('OrganizationAccess|%{names}, and %{count} more'), {
        names: names.slice(0, 2).join(', '),
        count: names.length - 2,
      });
    },
    errorMessage() {
      if (!this.hasError) return null;

      return this.isSearchTooBroad
        ? s__('OrganizationAccess|The user search took too long. Try a more specific search term.')
        : s__('OrganizationAccess|Members could not be searched. Try again later.');
    },
    noResultsText() {
      return this.errorMessage || s__('OrganizationAccess|No matching organization members.');
    },
  },
  methods: {
    onSearch(search) {
      this.search = search.trim();
    },
    onSelect(ids) {
      const known = Object.fromEntries(this.items.map(({ value, user }) => [value, user]));

      this.selectedIds = ids;
      this.selectedUsers = Object.fromEntries(ids.map((id) => [id, known[id]]));
      this.$emit(
        'input',
        ids.map((id) => this.selectedUsers[id]),
      );
    },
  },
};
</script>

<template>
  <gl-collapsible-listbox
    :toggle-id="toggleId"
    :items="items"
    :selected="selectedIds"
    :toggle-text="toggleText"
    :searching="isSearching"
    :no-results-text="noResultsText"
    :search-placeholder="s__('OrganizationAccess|Search by name or username')"
    multiple
    searchable
    block
    @search="onSearch"
    @select="onSelect"
  >
    <template #list-item="{ item }">
      <div class="gl-flex gl-items-center gl-gap-3">
        <gl-avatar :size="24" :src="item.user.avatarUrl" :entity-name="item.user.name" :alt="''" />
        <span class="gl-flex gl-flex-col">
          <span>{{ item.user.name }}</span>
          <span class="gl-text-subtle">@{{ item.user.username }}</span>
        </span>
      </div>
    </template>
    <template v-if="hasError && items.length" #footer>
      <gl-alert
        variant="danger"
        :dismissible="false"
        class="gl-m-2"
        data-testid="organization-users-select-error-alert"
      >
        {{ errorMessage }}
      </gl-alert>
    </template>
  </gl-collapsible-listbox>
</template>
