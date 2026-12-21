<script>
import {
  GlAvatarLabeled,
  GlAvatarLink,
  GlAvatar,
  GlLink,
  GlPopover,
  GlSprintf,
  GlTooltipDirective,
} from '@gitlab/ui';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { ACCESS_LEVEL_MINIMAL_ACCESS_INTEGER } from '~/access_level/constants';
import { TYPENAME_GROUP } from '~/graphql_shared/constants';
import { convertToGraphQLId, getIdFromGraphQLId } from '~/graphql_shared/utils';
import { ERROR_POLICY_ALL } from '~/lib/graphql';
import { groupGroupMembersPath } from '~/lib/utils/path_helpers/group';
import { formatNumber, n__, s__, sprintf } from '~/locale';
import { USER_POPOVER_DELAY } from '~/vue_shared/components/user_popover/constants';
import groupPopoverQuery from './group_popover.query.graphql';

const MAX_MEMBER_AVATARS = 6;
// Above this, the API returns `MEMBERS_COUNT_LIMIT + 1` and the popover shows "1,000+".
const MEMBERS_COUNT_LIMIT = 1000;

export default {
  name: 'GroupPopover',
  components: {
    GlAvatarLabeled,
    GlAvatarLink,
    GlAvatar,
    GlLink,
    GlPopover,
    GlSprintf,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  props: {
    target: {
      type: HTMLElement,
      required: true,
    },
    groupId: {
      type: String,
      required: true,
    },
    groupName: {
      type: String,
      required: false,
      default: '',
    },
    placement: {
      type: String,
      required: false,
      default: 'top',
    },
    container: {
      type: String,
      required: false,
      default: null,
    },
    show: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  data() {
    return {
      group: null,
    };
  },
  apollo: {
    group: {
      query: groupPopoverQuery,
      // A user who can read the group but not its members gets the group, and an
      // error for `groupMembers`. Keep the group.
      errorPolicy: ERROR_POLICY_ALL,
      // Look the group up by ID: after a rename, a saved mention still links to the old path.
      variables() {
        return {
          id: convertToGraphQLId(TYPENAME_GROUP, this.groupId),
          first: MAX_MEMBER_AVATARS,
          countLimit: MEMBERS_COUNT_LIMIT,
        };
      },
      update: (data) => data.groups?.nodes?.[0] || null,
      error(error) {
        const onlyMembersErrors = error.graphQLErrors?.every(({ path }) =>
          path?.includes('groupMembers'),
        );

        if (error.networkError || !onlyMembersErrors) Sentry.captureException(error);
      },
    },
  },
  computed: {
    loading() {
      return this.$apollo.queries.group.loading;
    },
    displayName() {
      return this.group?.fullName || this.groupName;
    },
    groupMembers() {
      return this.group?.groupMembers || null;
    },
    // A mention does not notify pending invites, which have no user yet, or minimal access members.
    members() {
      return (this.groupMembers?.nodes || [])
        .filter(
          ({ accessLevel }) => accessLevel?.integerValue !== ACCESS_LEVEL_MINIMAL_ACCESS_INTEGER,
        )
        .map(({ user }) => user)
        .filter(Boolean);
    },
    membersCount() {
      return this.group?.groupMembersCount || 0;
    },
    membersCountOverLimit() {
      return this.membersCount > MEMBERS_COUNT_LIMIT;
    },
    mentionsDisabled() {
      return Boolean(this.group?.mentionsDisabled);
    },
    membersPath() {
      return groupGroupMembersPath(this.group.fullPath, { with_inherited_permissions: 'exclude' });
    },
    hiddenMembersCount() {
      // Over the limit, the link already says "1,000+", so do not guess the rest.
      if (this.membersCountOverLimit) return 0;

      return Math.max(0, this.membersCount - this.members.length);
    },
    membersLinkText() {
      if (!this.membersCount) return s__('GroupPopover|View direct members');

      if (this.membersCountOverLimit) {
        return sprintf(s__('GroupPopover|View %{count}+ direct members'), {
          count: formatNumber(MEMBERS_COUNT_LIMIT),
        });
      }

      return sprintf(
        n__(
          'GroupPopover|View %{count} direct member',
          'GroupPopover|View %{count} direct members',
          this.membersCount,
        ),
        { count: formatNumber(this.membersCount) },
      );
    },
  },
  methods: {
    formatNumber,
    getIdFromGraphQLId,
  },
  USER_POPOVER_DELAY,
};
</script>

<template>
  <gl-popover
    :show="show"
    :target="target"
    :delay="$options.USER_POPOVER_DELAY"
    :placement="placement"
    :container="container"
    boundary="viewport"
    triggers="hover focus manual"
    data-testid="group-popover"
  >
    <div
      v-if="loading"
      class="gl-flex gl-w-20 gl-flex-col gl-gap-3"
      data-testid="group-popover-loading"
    >
      <div class="gl-flex gl-gap-3">
        <div class="gl-animate-skeleton-loader gl-h-8 gl-w-8 gl-shrink-0 gl-rounded-base"></div>
        <div class="gl-flex gl-grow gl-flex-col gl-gap-2">
          <div class="gl-animate-skeleton-loader gl-h-3 gl-rounded-base"></div>
          <div class="gl-animate-skeleton-loader gl-h-3 !gl-max-w-12 gl-rounded-base"></div>
        </div>
      </div>
      <div class="gl-animate-skeleton-loader gl-h-3 gl-rounded-base"></div>
    </div>
    <template v-else>
      <gl-avatar-labeled
        :size="32"
        shape="rect"
        :src="group && group.avatarUrl"
        :entity-name="displayName"
        :entity-id="group ? getIdFromGraphQLId(group.id) : 0"
        :label="displayName"
        :sub-label="group ? `@${group.fullPath}` : ''"
        class="gl-mb-3 gl-w-full gl-break-anywhere"
        data-testid="group-popover-header"
      />

      <p
        v-if="mentionsDisabled"
        class="gl-mb-3 gl-text-sm gl-text-subtle"
        data-testid="group-popover-mentions-disabled"
      >
        {{
          s__(
            'GroupPopover|Mentions are disabled for this group. Mentioning it does not notify its members.',
          )
        }}
      </p>

      <template v-if="groupMembers">
        <div
          v-if="members.length"
          class="gl-mb-3 gl-flex gl-flex-wrap gl-items-center gl-gap-2"
          data-testid="group-popover-members"
        >
          <gl-avatar-link
            v-for="member in members"
            :key="member.id"
            v-gl-tooltip
            :href="member.webPath"
            :title="member.name"
          >
            <gl-avatar :src="member.avatarUrl" :alt="member.name" :size="24" />
          </gl-avatar-link>
          <span
            v-if="hiddenMembersCount"
            class="gl-text-sm gl-text-subtle"
            data-testid="group-popover-more"
          >
            <gl-sprintf :message="s__('GroupPopover|+%{count} more')">
              <template #count>{{ formatNumber(hiddenMembersCount) }}</template>
            </gl-sprintf>
          </span>
        </div>

        <gl-link :href="membersPath" data-testid="group-popover-members-link">
          {{ membersLinkText }}
        </gl-link>
      </template>
    </template>
  </gl-popover>
</template>
