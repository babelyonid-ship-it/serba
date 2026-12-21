<script>
import { GlAlert, GlModal } from '@gitlab/ui';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { __, formatNumber, n__, s__, sprintf } from '~/locale';
import disableClaudeMembersMutation from '../../graphql/member_access/disable_claude_members.mutation.graphql';

export default {
  name: 'ClaudeMemberDisableModal',
  components: {
    GlAlert,
    GlModal,
  },
  props: {
    groupFullPath: {
      type: String,
      required: true,
    },
    members: {
      type: Array,
      required: true,
    },
    visible: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['change', 'disabled', 'disabled-after-close', 'hidden'],
  data() {
    return {
      isSubmitting: false,
      hasError: false,
      round: 0,
    };
  },
  computed: {
    onlyMember() {
      return this.members.length === 1 ? this.members[0].user : null;
    },
    title() {
      if (this.onlyMember) {
        return sprintf(
          s__('AiGovernance|Disable Claude access for %{name}?'),
          { name: this.onlyMember.name },
          false,
        );
      }

      return sprintf(
        n__(
          'AiGovernance|Disable Claude access for %{count} member?',
          'AiGovernance|Disable Claude access for %{count} members?',
          this.members.length,
        ),
        { count: formatNumber(this.members.length) },
      );
    },
    body() {
      if (this.onlyMember) {
        return sprintf(
          s__(
            'AiGovernance|%{name} can no longer use Claude in this group. They stay connected and can still use Claude in other groups. You can enable access again at any time.',
          ),
          { name: this.onlyMember.name },
          false,
        );
      }

      return s__(
        'AiGovernance|These members can no longer use Claude in this group. They stay connected and can still use Claude in other groups. You can enable access again at any time.',
      );
    },
    primaryAction() {
      return {
        text: s__('AiGovernance|Disable access'),
        attributes: {
          variant: 'danger',
          loading: this.isSubmitting,
          disabled: !this.members.length,
        },
      };
    },
    cancelAction() {
      return { text: __('Cancel'), attributes: { disabled: this.isSubmitting } };
    },
  },
  methods: {
    async disable() {
      if (this.isSubmitting || !this.members.length) return;

      this.isSubmitting = true;
      this.hasError = false;
      const { round } = this;

      try {
        const { data } = await this.$apollo.mutate({
          mutation: disableClaudeMembersMutation,
          variables: {
            groupPath: this.groupFullPath,
            userIds: this.members.map(({ user }) => user.id),
          },
        });
        const payload = data?.claudeMembersDisable;

        if (!payload?.users || payload.errors?.length) {
          this.failRound(round);
          return;
        }

        // An answer for a round the host closed gets its own event: the host should refresh its
        // list, and must not take it for the answer of a round that is open now.
        if (round !== this.round) {
          this.$emit('disabled-after-close', payload.users);
          return;
        }

        // Stays loading until the host closes the modal, after it has refreshed the list.
        this.$emit('disabled', payload.users);
      } catch (error) {
        Sentry.captureException(error);
        this.failRound(round);
      }
    },
    async failRound(round) {
      // The host closed the modal meanwhile, so there is no open round to show the error in.
      if (round !== this.round) return;

      this.isSubmitting = false;
      this.hasError = true;

      // Loading disabled the button that had the focus. The host may have closed the modal by now.
      await this.$nextTick();
      this.$refs.error?.focus();
    },
    // A request under way cannot be taken back, and after it the host is refreshing the list, so
    // until then only the host may close the modal.
    keepOpenWhileSubmitting(event) {
      if (this.isSubmitting && event.trigger) event.preventDefault();
    },
    reset() {
      this.round += 1;
      this.isSubmitting = false;
      this.hasError = false;
      this.$emit('hidden');
    },
  },
};
</script>

<template>
  <gl-modal
    :visible="visible"
    modal-id="claude-member-disable-modal"
    :title="title"
    :action-primary="primaryAction"
    :action-cancel="cancelAction"
    size="sm"
    @primary.prevent="disable"
    @change="$emit('change', $event)"
    @hide="keepOpenWhileSubmitting"
    @hidden="reset"
  >
    {{ body }}
    <gl-alert
      v-if="hasError"
      ref="error"
      variant="danger"
      :dismissible="false"
      class="gl-mt-4"
      data-testid="claude-member-disable-modal-error"
    >
      {{ s__('AiGovernance|Could not disable access. Try again.') }}
    </gl-alert>
  </gl-modal>
</template>
