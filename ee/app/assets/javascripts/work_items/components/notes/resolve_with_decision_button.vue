<script>
import { GlButtonGroup, GlDisclosureDropdown } from '@gitlab/ui';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { s__ } from '~/locale';
import toast from '~/vue_shared/plugins/global_toast';
import DecisionLogFormModal from 'ee/work_items/components/decision_log/decision_log_form_modal.vue';
import { createResolvedDecision } from 'ee/work_items/components/decision_log/create_resolved_decision';
import { findParticipantsWidget } from '~/work_items/utils';
import workItemParticipantsQuery from '~/work_items/graphql/work_item_participants.query.graphql';

export default {
  name: 'ResolveWithDecisionButton',
  components: {
    GlButtonGroup,
    GlDisclosureDropdown,
    DecisionLogFormModal,
  },
  inject: {
    isGroup: { default: false },
  },
  props: {
    workItemId: {
      type: String,
      required: true,
    },
    fullPath: {
      type: String,
      required: true,
    },
    workItemIid: {
      type: String,
      required: true,
    },
    discussionId: {
      type: String,
      required: false,
      default: '',
    },
    threadUrl: {
      type: String,
      required: false,
      default: '',
    },
  },
  emits: ['resolve'],
  data() {
    return {
      isFormVisible: false,
      isSaving: false,
      saveError: '',
      participants: [],
    };
  },
  computed: {
    resolveOptions() {
      return [
        {
          text: s__('WorkItemDecisionLog|Resolve with decision'),
          action: this.openForm,
          extraAttrs: { 'data-testid': 'resolve-with-decision-item' },
        },
      ];
    },
  },
  apollo: {
    participants: {
      query: workItemParticipantsQuery,
      variables() {
        return {
          fullPath: this.fullPath,
          iid: this.workItemIid,
        };
      },
      skip() {
        return !this.isFormVisible;
      },
      update({ namespace }) {
        return findParticipantsWidget(namespace?.workItem)?.participants?.nodes ?? [];
      },
      error(error) {
        Sentry.captureException(error);
      },
    },
  },
  methods: {
    openForm() {
      this.saveError = '';
      this.isFormVisible = true;
    },
    closeForm() {
      this.isFormVisible = false;
    },
    async save(fields) {
      this.saveError = '';
      this.isSaving = true;

      try {
        const { error } = await createResolvedDecision(this.$apollo.getClient(), {
          workItemId: this.workItemId,
          fullPath: this.fullPath,
          workItemIid: this.workItemIid,
          fields,
        });

        if (error) {
          this.saveError = error;
          return;
        }

        this.closeForm();
        toast(s__('WorkItemDecisionLog|Decision created.'));
        this.$emit('resolve');
      } catch (error) {
        this.saveError = s__(
          'WorkItemDecisionLog|Something went wrong when saving the decision. Please try again.',
        );
        Sentry.captureException(error);
      } finally {
        this.isSaving = false;
      }
    },
  },
};
</script>

<template>
  <div class="gl-flex @sm/panel:gl-ml-3 @sm/panel:gl-inline-flex">
    <gl-button-group class="gl-w-full">
      <slot />
      <gl-disclosure-dropdown
        :items="resolveOptions"
        icon="chevron-down"
        category="secondary"
        placement="bottom-end"
        :toggle-text="__('More resolve options')"
        text-sr-only
        no-caret
        data-testid="resolve-options-dropdown"
      />
    </gl-button-group>
    <!-- Every thread renders this button, so the form exists only while it is open. -->
    <decision-log-form-modal
      v-if="isFormVisible"
      visible
      :full-path="fullPath"
      :is-group="isGroup"
      :participants="participants"
      :discussion-id="discussionId"
      :thread-url="threadUrl"
      :saving="isSaving"
      :error-message="saveError"
      @save="save"
      @hide="closeForm"
    />
  </div>
</template>
