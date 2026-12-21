<script>
import { GlButton, GlDisclosureDropdownGroup, GlDisclosureDropdownItem, GlModal } from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import toast from '~/vue_shared/plugins/global_toast';
import { __, s__ } from '~/locale';
import { SOFTWARE_FACTORY_STATE_SENDABLE } from 'ee/work_items/constants';
import { workItemSoftwareFactoryQueryOptions } from 'ee/work_items/graphql/software_factory_query';
import workItemSendToSoftwareFactoryMutation from 'ee/work_items/graphql/work_item_send_to_software_factory.mutation.graphql';

export default {
  name: 'WorkItemSendToSoftwareFactory',
  components: {
    GlButton,
    GlDisclosureDropdownGroup,
    GlDisclosureDropdownItem,
    GlModal,
  },
  props: {
    workItemId: {
      type: String,
      required: true,
    },
    showAsDropdownItem: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['dropdown-action', 'error', 'modal-hidden'],
  data() {
    return {
      softwareFactoryState: null,
      hasStateError: false,
      isModalVisible: false,
      isSending: false,
      modalId: uniqueId('work-item-send-to-software-factory-modal-'),
    };
  },
  apollo: {
    softwareFactoryState: {
      ...workItemSoftwareFactoryQueryOptions,
      // After an error, vue-apollo subscribes again and delivers the cached state, so a flag
      // keeps the button hidden.
      error(error) {
        this.hasStateError = true;
        Sentry.captureException(error);
      },
    },
  },
  computed: {
    canSend() {
      return !this.hasStateError && this.softwareFactoryState === SOFTWARE_FACTORY_STATE_SENDABLE;
    },
    dropdownItem() {
      return { text: s__('DapSoftwareFactory|Send to Software Factory') };
    },
    actionPrimary() {
      return {
        // The dialog title names the Software Factory, so the button only says the action.
        text: __('Send'),
        attributes: { variant: 'confirm', loading: this.isSending },
      };
    },
    actionCancel() {
      return {
        text: __('Cancel'),
        attributes: { disabled: this.isSending },
      };
    },
  },
  methods: {
    openModal() {
      if (this.isSending) return;
      this.isModalVisible = true;
      this.$emit('dropdown-action');
    },
    onModalHide(event) {
      // While a send runs, only the code closes the dialog. A user close (X, Esc, backdrop) has a
      // trigger; the close after the request returns has none.
      if (this.isSending && event.trigger) event.preventDefault();
    },
    async send() {
      if (this.isSending) return;
      // The dialog stays open with a loading button until the send returns, so the user sees
      // that the click worked.
      this.isSending = true;
      try {
        const { data } = await this.$apollo.mutate({
          mutation: workItemSendToSoftwareFactoryMutation,
          variables: { input: { id: this.workItemId } },
        });
        const { errors } = data.workItemSendToSoftwareFactory;
        if (errors.length) {
          this.$emit('error', errors.join('\n'));
          return;
        }

        this.isModalVisible = false;
        // The button hides, so the toast tells screen reader users that the send worked.
        toast(s__('DapSoftwareFactory|Work item sent to the Software Factory.'));
        await this.refetchSoftwareFactory();
      } catch (error) {
        this.$emit(
          'error',
          s__(
            'DapSoftwareFactory|Could not send the work item to the Software Factory. Try again.',
          ),
        );
        Sentry.captureException(error);
      } finally {
        this.isSending = false;
        this.isModalVisible = false;
      }
    },
    async refetchSoftwareFactory() {
      try {
        await this.$apollo.queries.softwareFactoryState.refetch();
      } catch {
        // The error hook of the query hides the button.
      }
    },
  },
};
</script>

<template>
  <template v-if="canSend">
    <!-- The group lives here, not in WorkItemActions, so it renders only when Send is offered. -->
    <gl-disclosure-dropdown-group
      v-if="showAsDropdownItem"
      bordered
      border-position="bottom"
      class="@md/panel:gl-hidden"
      data-testid="work-item-send-to-software-factory-dropdown-group"
    >
      <gl-disclosure-dropdown-item
        :item="dropdownItem"
        icon="flow-ai"
        data-testid="work-item-send-to-software-factory-dropdown-item"
        @action="openModal"
      />
    </gl-disclosure-dropdown-group>
    <gl-button
      v-else
      :loading="isSending"
      icon="flow-ai"
      size="small"
      class="gl-hidden @md/panel:gl-inline-flex"
      data-testid="work-item-send-to-software-factory"
      @click="isModalVisible = true"
    >
      {{ s__('DapSoftwareFactory|Send to Software Factory') }}
    </gl-button>
  </template>
  <!-- Outside the canSend condition: a send ends canSend while the dialog is still open, and the
       dialog must close normally so that focus returns. -->
  <gl-modal
    v-model="isModalVisible"
    :modal-id="modalId"
    :title="s__('DapSoftwareFactory|Send to Software Factory?')"
    :action-primary="actionPrimary"
    :action-cancel="actionCancel"
    size="sm"
    data-testid="work-item-send-to-software-factory-modal"
    @primary.prevent="send"
    @hide="onModalHide"
    @hidden="$emit('modal-hidden')"
  >
    <ul class="gl-mb-0">
      <li>
        {{
          s__(
            'DapSoftwareFactory|You cannot turn off AI planning for this work item after you send it.',
          )
        }}
      </li>
      <li>
        {{
          s__(
            'DapSoftwareFactory|You cannot stop the Software Factory. To stop work, cancel each session.',
          )
        }}
      </li>
      <li>
        {{ s__('DapSoftwareFactory|GitLab Duo Developer starts work if the workplan is ready.') }}
      </li>
    </ul>
  </gl-modal>
</template>
