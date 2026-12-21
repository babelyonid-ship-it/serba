<script>
import {
  GlAlert,
  GlAvatarLabeled,
  GlAvatarLink,
  GlBadge,
  GlButton,
  GlCard,
  GlEmptyState,
  GlFilteredSearch,
  GlFilteredSearchToken,
  GlFormCheckbox,
  GlIcon,
  GlKeysetPagination,
  GlSkeletonLoader,
  GlSprintf,
  GlTable,
  GlTooltipDirective,
} from '@gitlab/ui';
import emptySearchSvg from '@gitlab/svgs/dist/illustrations/empty-state/empty-search-md.svg?url';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { __, formatNumber, n__, s__, sprintf } from '~/locale';
import { setUrlParams, updateHistory } from '~/lib/utils/url_utility';
import {
  FILTERED_SEARCH_TERM,
  OPERATORS_IS,
} from '~/vue_shared/components/filtered_search_bar/constants';
import getClaudeMembersQuery from '../../graphql/member_access/claude_members.query.graphql';
import {
  MEMBER_ACCESS_DISABLED,
  MEMBER_ACCESS_ENABLED,
  MEMBER_ACCESS_LABELS,
  MEMBER_CONNECTION_CONNECTED,
  MEMBER_CONNECTION_FILTERS,
  MEMBER_CONNECTION_LABELS,
  MEMBER_CONNECTION_UNKNOWN,
  MEMBER_SORT_NAME_ASC,
  MEMBER_SORT_NAME_DESC,
  MEMBERS_ACTION_LIMIT,
  MEMBERS_PAGE_SIZE,
} from './constants';

const TOKEN_TYPE_ACCESS = 'access';
const TOKEN_TYPE_CONNECTION = 'connection';

const ACCESS_FILTERS = Object.keys(MEMBER_ACCESS_LABELS);
const FILTER_VALUES = {
  [TOKEN_TYPE_ACCESS]: ACCESS_FILTERS,
  [TOKEN_TYPE_CONNECTION]: MEMBER_CONNECTION_FILTERS,
};

const URL_PARAM_SEARCH = 'search';
const URL_PARAM_SORT = 'sort';

const toUrlValue = (value) => value.toLowerCase();
const fromUrlValue = (value, allowed) => {
  const enumValue = typeof value === 'string' ? value.toUpperCase() : null;

  return allowed.includes(enumValue) ? enumValue : null;
};

export default {
  name: 'ClaudeMembersList',
  components: {
    GlAlert,
    GlAvatarLabeled,
    GlAvatarLink,
    GlBadge,
    GlButton,
    GlCard,
    GlEmptyState,
    GlFilteredSearch,
    GlFormCheckbox,
    GlIcon,
    GlKeysetPagination,
    GlSkeletonLoader,
    GlSprintf,
    GlTable,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  props: {
    groupFullPath: {
      type: String,
      required: true,
    },
    // Controlled, so that whoever runs an action can drop the members it changed.
    selected: {
      type: Array,
      required: false,
      default: () => [],
    },
    busy: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['select', 'disable', 'enable'],
  data() {
    const params = new URLSearchParams(window.location.search);
    const filter = {
      search: (params.get(URL_PARAM_SEARCH) ?? '').trim(),
      access: fromUrlValue(params.get(TOKEN_TYPE_ACCESS), ACCESS_FILTERS),
      connection: fromUrlValue(params.get(TOKEN_TYPE_CONNECTION), MEMBER_CONNECTION_FILTERS),
    };

    return {
      members: null,
      filter,
      filterValue: this.tokensFor(filter),
      sort:
        fromUrlValue(params.get(URL_PARAM_SORT), [MEMBER_SORT_NAME_ASC, MEMBER_SORT_NAME_DESC]) ??
        MEMBER_SORT_NAME_ASC,
      after: null,
      before: null,
      hasError: false,
      showConnection: true,
      hasKnownConnection: false,
    };
  },
  apollo: {
    members: {
      query: getClaudeMembersQuery,
      variables() {
        return this.queryVariables;
      },
      update(data) {
        return data.claudeMembers ?? null;
      },
      result({ data }) {
        if (!data) return;

        this.hasError = false;
        // An empty page says nothing about the connection, so the column stays as it was.
        if (!this.rows.length) return;

        // Once a connection is known the column stays, so it does not come and go between pages.
        this.hasKnownConnection ||= this.rows.some(
          ({ connection }) => connection !== MEMBER_CONNECTION_UNKNOWN,
        );
        this.showConnection = this.hasKnownConnection;
      },
      error(error) {
        this.hasError = true;
        Sentry.captureException(error);
      },
    },
  },
  computed: {
    queryVariables() {
      return {
        fullPath: this.groupFullPath,
        search: this.filter.search || null,
        access: this.filter.access,
        connection: this.filter.connection,
        sort: this.sort,
        first: this.before ? null : MEMBERS_PAGE_SIZE,
        last: this.before ? MEMBERS_PAGE_SIZE : null,
        after: this.after,
        before: this.before,
      };
    },
    isLoading() {
      return this.$apollo.queries.members.loading;
    },
    isFirstLoad() {
      return this.isLoading && !this.members;
    },
    rows() {
      return (this.members?.nodes ?? []).filter(({ user }) => user);
    },
    pageInfo() {
      return this.members?.pageInfo ?? {};
    },
    hasPages() {
      return Boolean(this.pageInfo.hasNextPage || this.pageInfo.hasPreviousPage);
    },
    isEmpty() {
      return !this.isLoading && !this.rows.length;
    },
    sortDesc() {
      return this.sort === MEMBER_SORT_NAME_DESC;
    },
    tokens() {
      const tokens = [
        {
          type: TOKEN_TYPE_ACCESS,
          icon: 'lock',
          title: s__('AiGovernance|Access'),
          token: GlFilteredSearchToken,
          unique: true,
          operators: OPERATORS_IS,
          options: Object.entries(MEMBER_ACCESS_LABELS).map(([value, title]) => ({ value, title })),
        },
      ];

      if (this.showConnection) {
        tokens.push({
          type: TOKEN_TYPE_CONNECTION,
          icon: 'connected',
          title: s__('AiGovernance|Connection'),
          token: GlFilteredSearchToken,
          unique: true,
          operators: OPERATORS_IS,
          options: MEMBER_CONNECTION_FILTERS.map((value) => ({
            value,
            title: MEMBER_CONNECTION_LABELS[value],
          })),
        });
      }

      return tokens;
    },
    fields() {
      return [
        {
          key: 'select',
          thClass: 'gl-w-8',
          tdClass: '!gl-align-middle',
        },
        {
          key: 'user',
          label: __('User'),
          sortable: true,
          isRowHeader: true,
          tdClass: '!gl-align-middle',
        },
        ...(this.showConnection
          ? [
              {
                key: 'connection',
                label: s__('AiGovernance|Connection'),
                tdClass: '!gl-align-middle',
              },
            ]
          : []),
        {
          key: 'actions',
          label: __('Actions'),
          thAlignRight: true,
          tdClass: '!gl-align-middle gl-text-right',
        },
      ];
    },
    selectedIds() {
      return this.selected.map(({ user }) => user.id);
    },
    selectableRows() {
      return this.rows.filter((member) => !this.isSelf(member));
    },
    allOnPageSelected() {
      return (
        this.selectableRows.length > 0 &&
        this.selectableRows.every((member) => this.isSelected(member))
      );
    },
    someOnPageSelected() {
      return (
        !this.allOnPageSelected && this.selectableRows.some((member) => this.isSelected(member))
      );
    },
    selectedEnabled() {
      return this.selected.filter(({ access }) => access === MEMBER_ACCESS_ENABLED);
    },
    selectedDisabled() {
      return this.selected.filter(({ access }) => access === MEMBER_ACCESS_DISABLED);
    },
    isEnableOverLimit() {
      return this.selectedDisabled.length > MEMBERS_ACTION_LIMIT;
    },
    isDisableOverLimit() {
      return this.selectedEnabled.length > MEMBERS_ACTION_LIMIT;
    },
    selectedText() {
      return this.selected.length
        ? sprintf(
            n__(
              'AiGovernance|%{count} member selected',
              'AiGovernance|%{count} members selected',
              this.selected.length,
            ),
            { count: formatNumber(this.selected.length) },
          )
        : '';
    },
    limitText() {
      return sprintf(
        s__('AiGovernance|You can change access for up to %{limit} members at a time.'),
        { limit: MEMBERS_ACTION_LIMIT },
      );
    },
  },
  methods: {
    tokensFor({ search, access, connection }) {
      return [
        ...(access ? [{ type: TOKEN_TYPE_ACCESS, value: { data: access, operator: '=' } }] : []),
        ...(connection
          ? [{ type: TOKEN_TYPE_CONNECTION, value: { data: connection, operator: '=' } }]
          : []),
        ...(search ? [{ type: FILTERED_SEARCH_TERM, value: { data: search } }] : []),
      ];
    },
    userId({ user }) {
      return getIdFromGraphQLId(user.id);
    },
    isSelf(member) {
      return this.userId(member) === window.gon?.current_user_id;
    },
    isSelected({ user }) {
      return this.selectedIds.includes(user.id);
    },
    isDisabled({ access }) {
      return access === MEMBER_ACCESS_DISABLED;
    },
    isUnknown({ connection }) {
      return connection === MEMBER_CONNECTION_UNKNOWN;
    },
    isConnected({ connection }) {
      return connection === MEMBER_CONNECTION_CONNECTED;
    },
    connectionLabel({ connection }) {
      return MEMBER_CONNECTION_LABELS[connection] ?? connection;
    },
    // Vue escapes a bound attribute itself; escaping the name here too would be read out as `&amp;`.
    enableLabel({ user }) {
      return sprintf(s__('AiGovernance|Enable access for %{name}'), { name: user.name }, false);
    },
    disableLabel({ user }) {
      return sprintf(s__('AiGovernance|Disable access for %{name}'), { name: user.name }, false);
    },
    selfActionLabel(member) {
      return this.isDisabled(member)
        ? s__('AiGovernance|Enable access')
        : s__('AiGovernance|Disable access');
    },
    selfActionReason(member) {
      return this.isDisabled(member)
        ? s__("AiGovernance|You can't enable your own access.")
        : s__("AiGovernance|You can't disable your own access.");
    },
    // The loading row gets the same attributes, and it is not a member.
    rowAttrs(item, type) {
      return type === 'row' ? { 'data-testid': 'claude-member-row' } : {};
    },
    onSubmit(terms) {
      const filter = { search: '', access: null, connection: null };
      const words = [];

      terms.forEach((term) => {
        // The search bar hands over typed words as plain strings and only tokens as objects.
        const data = typeof term === 'string' ? term : term?.value?.data;
        if (typeof data !== 'string' || !data.trim()) return;

        if (Object.hasOwn(FILTER_VALUES, term.type)) {
          // A value typed by hand instead of picked is not one the API takes.
          if (FILTER_VALUES[term.type].includes(data)) filter[term.type] = data;
        } else {
          words.push(data.trim());
        }
      });

      filter.search = words.join(' ');
      this.applyFilter(filter);
    },
    onClear() {
      this.applyFilter({ search: '', access: null, connection: null });
    },
    applyFilter(filter) {
      this.filter = filter;
      // Shows only what was applied, so a value the list does not offer leaves the bar.
      this.filterValue = this.tokensFor(filter);
      this.toFirstPage();
      // A filter can hide selected members, and a bulk action would still change them.
      this.$emit('select', []);
      this.writeUrl();
    },
    onSortChanged({ sortDesc }) {
      this.sort = sortDesc ? MEMBER_SORT_NAME_DESC : MEMBER_SORT_NAME_ASC;
      this.toFirstPage();
      this.writeUrl();
    },
    toFirstPage() {
      this.after = null;
      this.before = null;
    },
    onNext(endCursor) {
      this.after = endCursor;
      this.before = null;
    },
    onPrev(startCursor) {
      this.before = startCursor;
      this.after = null;
    },
    writeUrl() {
      const { search, access, connection } = this.filter;

      updateHistory({
        url: setUrlParams({
          [URL_PARAM_SEARCH]: search || null,
          [TOKEN_TYPE_ACCESS]: access ? toUrlValue(access) : null,
          [TOKEN_TYPE_CONNECTION]: connection ? toUrlValue(connection) : null,
          [URL_PARAM_SORT]: this.sortDesc ? toUrlValue(this.sort) : null,
          // The array form is not read, so it would stay in the address next to the real filter.
          [`${TOKEN_TYPE_ACCESS}[]`]: null,
          [`${TOKEN_TYPE_CONNECTION}[]`]: null,
        }),
        replace: true,
      });
    },
    toggleRow(member, checked) {
      this.$emit(
        'select',
        checked
          ? [...this.selected, member]
          : this.selected.filter(({ user }) => user.id !== member.user.id),
      );
    },
    toggleAllOnPage(checked) {
      const pageIds = this.selectableRows.map(({ user }) => user.id);
      const others = this.selected.filter(({ user }) => !pageIds.includes(user.id));

      this.$emit('select', checked ? [...others, ...this.selectableRows] : others);
    },
  },
  emptySearchSvg,
  skeletonRows: 3,
};
</script>

<template>
  <div>
    <gl-filtered-search
      v-model="filterValue"
      :placeholder="s__('AiGovernance|Search or filter members')"
      :available-tokens="tokens"
      :clear-button-title="__('Clear')"
      :close-button-title="__('Close')"
      terms-as-tokens
      @submit="onSubmit"
      @clear="onClear"
    />

    <div role="status" class="gl-sr-only" data-testid="claude-members-selection-status">
      {{ selectedText }}
    </div>

    <gl-alert
      v-if="hasError"
      variant="danger"
      :dismissible="false"
      class="gl-mt-5"
      data-testid="claude-members-error"
    >
      {{ s__('AiGovernance|Could not load members. Refresh the page to try again.') }}
    </gl-alert>

    <gl-card v-else class="gl-mt-5" body-class="!gl-p-0">
      <div
        v-if="selected.length"
        class="gl-border-b gl-flex gl-flex-wrap gl-items-center gl-gap-3 gl-bg-subtle gl-px-5 gl-py-3"
        data-testid="claude-members-bulk-bar"
      >
        <span class="gl-font-bold" data-testid="claude-members-selected-count">
          {{ selectedText }}
        </span>
        <span
          v-if="isEnableOverLimit || isDisableOverLimit"
          class="gl-text-subtle"
          data-testid="claude-members-limit"
        >
          {{ limitText }}
        </span>
        <div class="gl-ml-auto gl-flex gl-flex-wrap gl-gap-3">
          <gl-button
            size="small"
            :disabled="busy || isEnableOverLimit || !selectedDisabled.length"
            data-testid="claude-members-bulk-enable"
            @click="$emit('enable', selectedDisabled)"
          >
            {{ s__('AiGovernance|Enable access') }}
          </gl-button>
          <gl-button
            size="small"
            category="secondary"
            variant="danger"
            :disabled="busy || isDisableOverLimit || !selectedEnabled.length"
            data-testid="claude-members-bulk-disable"
            @click="$emit('disable', selectedEnabled)"
          >
            {{ s__('AiGovernance|Disable access') }}
          </gl-button>
          <gl-button
            size="small"
            category="tertiary"
            data-testid="claude-members-clear-selection"
            @click="$emit('select', [])"
          >
            {{ s__('AiGovernance|Clear selection') }}
          </gl-button>
        </div>
      </div>

      <div v-if="isFirstLoad" class="gl-p-5" data-testid="claude-members-skeleton">
        <gl-skeleton-loader v-for="row in $options.skeletonRows" :key="row" :lines="2" />
      </div>

      <gl-empty-state
        v-else-if="isEmpty"
        :title="__('No results found')"
        :description="__('Edit your search and try again.')"
        :svg-path="$options.emptySearchSvg"
        :svg-height="100"
        class="gl-py-6"
        data-testid="claude-members-empty"
      />

      <gl-table
        v-else
        :fields="fields"
        :items="rows"
        :busy="isLoading"
        sort-by="user"
        :sort-desc="sortDesc"
        no-local-sorting
        no-sort-reset
        class="!gl-mb-0"
        :tbody-tr-attr="rowAttrs"
        @sort-changed="onSortChanged"
      >
        <template #table-caption>
          <span class="gl-sr-only">{{ s__('AiGovernance|Members and their Claude access') }}</span>
        </template>

        <template #head(select)>
          <gl-form-checkbox
            :checked="allOnPageSelected"
            :indeterminate="someOnPageSelected"
            :disabled="!selectableRows.length"
            class="gl-m-0"
            data-testid="claude-members-select-all"
            @change="toggleAllOnPage"
          >
            <span class="gl-sr-only">{{
              s__('AiGovernance|Select all members on this page')
            }}</span>
          </gl-form-checkbox>
        </template>

        <template #cell(select)="{ item }">
          <gl-form-checkbox
            :checked="isSelected(item)"
            :disabled="isSelf(item)"
            class="gl-m-0"
            data-testid="claude-member-select"
            @change="toggleRow(item, $event)"
          >
            <span class="gl-sr-only">
              <gl-sprintf :message="s__('AiGovernance|Select %{name}')">
                <template #name>{{ item.user.name }}</template>
              </gl-sprintf>
            </span>
          </gl-form-checkbox>
        </template>

        <template #cell(user)="{ item }">
          <gl-avatar-link :href="item.user.webPath" data-testid="claude-member-user">
            <gl-avatar-labeled
              :size="32"
              :src="item.user.avatarUrl"
              :entity-id="userId(item)"
              :entity-name="item.user.name"
              :label="item.user.name"
              :sub-label="`@${item.user.username}`"
            >
              <template #meta>
                <gl-badge
                  v-if="isDisabled(item)"
                  variant="danger"
                  class="gl-ml-2"
                  data-testid="claude-member-access-disabled"
                >
                  {{ s__('AiGovernance|Access disabled') }}
                </gl-badge>
                <gl-badge
                  v-if="isSelf(item)"
                  variant="neutral"
                  class="gl-ml-2"
                  data-testid="claude-member-self"
                >
                  {{ __("It's you") }}
                </gl-badge>
              </template>
            </gl-avatar-labeled>
          </gl-avatar-link>
        </template>

        <template #cell(connection)="{ item }">
          <span
            class="gl-inline-flex gl-items-center gl-gap-2"
            data-testid="claude-member-connection"
          >
            <gl-icon
              :name="isConnected(item) ? 'status-active' : 'status-neutral'"
              :variant="isConnected(item) ? 'success' : 'subtle'"
              :size="12"
            />
            {{ connectionLabel(item) }}
            <gl-button
              v-if="isUnknown(item)"
              v-gl-tooltip
              :title="s__('AiGovernance|GitLab can\'t show this member\'s connection yet.')"
              :aria-label="s__('AiGovernance|GitLab can\'t show this member\'s connection yet.')"
              icon="information-o"
              category="tertiary"
              size="small"
              data-testid="claude-member-connection-help"
            />
          </span>
        </template>

        <template #cell(actions)="{ item }">
          <gl-button
            v-if="isSelf(item)"
            v-gl-tooltip
            :title="selfActionReason(item)"
            size="small"
            disabled
            data-testid="claude-member-self-action"
          >
            {{ selfActionLabel(item) }}
          </gl-button>
          <gl-button
            v-else-if="isDisabled(item)"
            size="small"
            :disabled="busy"
            :aria-label="enableLabel(item)"
            data-testid="claude-member-enable"
            @click="$emit('enable', [item])"
          >
            {{ s__('AiGovernance|Enable access') }}
          </gl-button>
          <gl-button
            v-else
            size="small"
            :disabled="busy"
            :aria-label="disableLabel(item)"
            data-testid="claude-member-disable"
            @click="$emit('disable', [item])"
          >
            {{ s__('AiGovernance|Disable access') }}
          </gl-button>
        </template>
      </gl-table>
    </gl-card>

    <div v-if="hasPages && !hasError" class="gl-mt-5 gl-flex gl-justify-center">
      <gl-keyset-pagination
        :has-previous-page="pageInfo.hasPreviousPage"
        :has-next-page="pageInfo.hasNextPage"
        :start-cursor="pageInfo.startCursor"
        :end-cursor="pageInfo.endCursor"
        data-testid="claude-members-pagination"
        @prev="onPrev"
        @next="onNext"
      />
    </div>
  </div>
</template>
