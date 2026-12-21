<script>
import { GlAlert, GlToastMixin } from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { MountingPortal } from 'portal-vue';
import { fetchPolicies } from '~/lib/graphql';
import { n__, s__, sprintf } from '~/locale';
import { getPageParams } from '~/packages_and_registries/shared/utils';
import DynamicPanel from '~/vue_shared/components/dynamic_panel.vue';
import ErrorsAlert from '~/vue_shared/components/errors_alert.vue';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import {
  NAMESPACE_PERMISSION_CREATE_REPOSITORY,
  REPOSITORY_FORMAT_DEBIAN,
  REPOSITORY_FORMAT_RPM,
  SIGNING_KEYS_PAGE_SIZE,
} from '../../constants';
import { availableRepositoryFormats } from '../../formats';
import deleteDebianSigningKeyMutation from '../../graphql/mutations/delete_debian_signing_key.mutation.graphql';
import deleteRpmSigningKeyMutation from '../../graphql/mutations/delete_rpm_signing_key.mutation.graphql';
import setDefaultDebianSigningKeyMutation from '../../graphql/mutations/set_default_debian_signing_key.mutation.graphql';
import setDefaultRpmSigningKeyMutation from '../../graphql/mutations/set_default_rpm_signing_key.mutation.graphql';
import getDebianSigningKeysQuery from '../../graphql/queries/get_debian_signing_keys.query.graphql';
import getRpmSigningKeysQuery from '../../graphql/queries/get_rpm_signing_keys.query.graphql';
import { evictDebianSigningKeys, evictRpmSigningKeys } from '../../graphql/utils/cache_update';
import { permissionAllows } from '../../graphql/utils/permissions';
import SigningKeyDeleteModal from './signing_key_delete_modal.vue';
import SigningKeyForm from './signing_key_form.vue';
import SigningKeysCard from './signing_keys_card.vue';
import { reportError, retryErrorMessage } from './utils';

const SET_DEFAULT_ERROR = s__('ArtifactRegistry|The signing key could not be set as the default.');
const DELETE_ERROR = s__('ArtifactRegistry|The signing key could not be deleted.');

const setDefaultErrorMessage = (error) =>
  retryErrorMessage(error, SET_DEFAULT_ERROR, (seconds) =>
    n__(
      'ArtifactRegistry|The signing key could not be set as the default. Try again in %{seconds} second.',
      'ArtifactRegistry|The signing key could not be set as the default. Try again in %{seconds} seconds.',
      seconds,
    ),
  );

const deleteErrorMessage = (error) =>
  retryErrorMessage(error, DELETE_ERROR, (seconds) =>
    n__(
      'ArtifactRegistry|The signing key could not be deleted. Try again in %{seconds} second.',
      'ArtifactRegistry|The signing key could not be deleted. Try again in %{seconds} seconds.',
      seconds,
    ),
  );

const KEY_ACTIONS = {
  [REPOSITORY_FORMAT_DEBIAN]: {
    keys: 'debianSigningKeys',
    pageCursor: 'debianPageCursor',
    card: 'debianCard',
    setDefaultMutation: setDefaultDebianSigningKeyMutation,
    deleteMutation: deleteDebianSigningKeyMutation,
    evict: evictDebianSigningKeys,
    setDefaultToast: s__('ArtifactRegistry|Debian signing key %{name} is now the default.'),
    deletedToast: s__('ArtifactRegistry|Debian signing key %{name} was deleted.'),
    notFoundToast: s__(
      'ArtifactRegistry|Debian signing key %{name} could not be found. It may already have been deleted.',
    ),
  },
  [REPOSITORY_FORMAT_RPM]: {
    keys: 'rpmSigningKeys',
    pageCursor: 'pageCursor',
    card: 'card',
    setDefaultMutation: setDefaultRpmSigningKeyMutation,
    deleteMutation: deleteRpmSigningKeyMutation,
    evict: evictRpmSigningKeys,
    setDefaultToast: s__('ArtifactRegistry|RPM signing key %{name} is now the default.'),
    deletedToast: s__('ArtifactRegistry|RPM signing key %{name} was deleted.'),
    notFoundToast: s__(
      'ArtifactRegistry|RPM signing key %{name} could not be found. It may already have been deleted.',
    ),
  },
};

const noActionErrors = () => ({ [REPOSITORY_FORMAT_DEBIAN]: [], [REPOSITORY_FORMAT_RPM]: [] });
const notSettingDefault = () => ({
  [REPOSITORY_FORMAT_DEBIAN]: false,
  [REPOSITORY_FORMAT_RPM]: false,
});

export default {
  name: 'ArtifactRegistrySigningKeysPanel',
  components: {
    DynamicPanel,
    ErrorsAlert,
    GlAlert,
    MountingPortal,
    SigningKeyDeleteModal,
    SigningKeyForm,
    SigningKeysCard,
  },
  mixins: [GlToastMixin, glFeatureFlagsMixin()],
  inject: {
    organizationGid: {},
    isRegistryReadOnly: { default: false },
    isRegistryDeleteBlocked: { default: false },
  },
  props: {
    open: {
      type: Boolean,
      required: true,
    },
    permissions: {
      type: Object,
      required: false,
      default: null,
    },
    addKeyFormat: {
      type: String,
      required: false,
      default: null,
    },
    formats: {
      type: Array,
      required: false,
      default: null,
    },
  },
  emits: ['close', 'key-created'],
  data() {
    return {
      headingId: uniqueId('signing-keys-panel-heading-'),
      rpmSigningKeys: undefined,
      pageCursor: {},
      debianSigningKeys: undefined,
      debianPageCursor: {},
      isSettingDefault: notSettingDefault(),
      actionErrors: noActionErrors(),
      showDeleteModal: false,
      deleteTarget: null,
      isDeleting: false,
      deleteErrors: [],
      focusAfterDeleteHidden: null,
      actionGeneration: 0,
    };
  },
  apollo: {
    rpmSigningKeys: {
      query: getRpmSigningKeysQuery,
      fetchPolicy: fetchPolicies.CACHE_AND_NETWORK,
      // A reload after a late change must not join a read Artifact Registry answered before it.
      context: { queryDeduplication: false },
      variables() {
        return {
          organizationId: this.organizationGid,
          first: SIGNING_KEYS_PAGE_SIZE,
          ...getPageParams(this.pageCursor, SIGNING_KEYS_PAGE_SIZE),
        };
      },
      skip() {
        return !this.open || !this.showsCard(REPOSITORY_FORMAT_RPM);
      },
      update({ organization }) {
        return organization?.artifactCentral?.rpmSigningKeys ?? null;
      },
      error() {
        this.rpmSigningKeys = null;
      },
      // A failed re-read still carries the previous keys, which `update` re-applies after `error`;
      // this runs last, so the clear sticks. The alert replacing the card can drop focus to
      // <body>, so take it back, but never from elsewhere on the page.
      result({ error }) {
        if (!error) return;

        this.rpmSigningKeys = null;
        this.focusIfLost(this.focus);
      },
    },
    debianSigningKeys: {
      query: getDebianSigningKeysQuery,
      fetchPolicy: fetchPolicies.CACHE_AND_NETWORK,
      context: { queryDeduplication: false },
      variables() {
        return {
          organizationId: this.organizationGid,
          first: SIGNING_KEYS_PAGE_SIZE,
          ...getPageParams(this.debianPageCursor, SIGNING_KEYS_PAGE_SIZE),
        };
      },
      skip() {
        return !this.open || !this.showsCard(REPOSITORY_FORMAT_DEBIAN);
      },
      update({ organization }) {
        return organization?.artifactCentral?.debianSigningKeys ?? null;
      },
      error() {
        this.debianSigningKeys = null;
      },
      result({ error }) {
        if (!error) return;

        this.debianSigningKeys = null;
        this.focusIfLost(this.focus);
      },
    },
  },
  computed: {
    isLoadingRpm() {
      // Keep the keys from the last open on screen while the refetch runs.
      return this.$apollo.queries.rpmSigningKeys.loading && !this.rpmSigningKeys;
    },
    isFetchingRpm() {
      return this.$apollo.queries.rpmSigningKeys.loading;
    },
    isRpmUnavailable() {
      return !this.isLoadingRpm && this.rpmSigningKeys === null;
    },
    isLoadingDebian() {
      return this.$apollo.queries.debianSigningKeys.loading && !this.debianSigningKeys;
    },
    isFetchingDebian() {
      return this.$apollo.queries.debianSigningKeys.loading;
    },
    isDebianUnavailable() {
      return !this.isLoadingDebian && this.debianSigningKeys === null;
    },
    formFormat() {
      return this.hasCard(this.addKeyFormat) ? this.addKeyFormat : null;
    },
    canAddKeys() {
      return (
        !this.isRegistryReadOnly &&
        permissionAllows(this.permissions, NAMESPACE_PERMISSION_CREATE_REPOSITORY)
      );
    },
    canDeleteKeys() {
      return (
        !this.isRegistryDeleteBlocked &&
        permissionAllows(this.permissions, NAMESPACE_PERMISSION_CREATE_REPOSITORY)
      );
    },
  },
  watch: {
    open(open) {
      if (open) {
        this.focus();
      } else {
        // Reset on close, not open, so reopening does not fetch the old page first.
        this.pageCursor = {};
        this.debianPageCursor = {};
        this.showDeleteModal = false;
        this.actionErrors = noActionErrors();
        this.deleteErrors = [];
        this.focusAfterDeleteHidden = null;
        this.actionGeneration += 1;
        this.isDeleting = false;
        this.isSettingDefault = notSettingDefault();
      }
    },
  },
  mounted() {
    document.addEventListener('keydown', this.handleKeydown);
  },
  beforeUnmount() {
    document.removeEventListener('keydown', this.handleKeydown);
  },
  methods: {
    hasCard(format) {
      return availableRepositoryFormats({ glFeatures: this.glFeatures }).includes(format);
    },
    showsCard(format) {
      return (
        this.hasCard(format) &&
        (this.formats === null || this.formats.includes(format)) &&
        (this.formFormat === null || this.formFormat === format)
      );
    },
    focus() {
      this.$nextTick(() => {
        const panel = this.$refs.panel?.$el;

        if (panel && !panel.contains(document.activeElement)) panel.focus();
      });
    },
    hasPriorEscapeHandler() {
      const active = document.activeElement;

      return (
        document.body.classList.contains('modal-open') ||
        document.querySelector('.gl-drawer') != null ||
        ['INPUT', 'TEXTAREA', 'SELECT'].includes(active?.tagName)
      );
    },
    handleKeydown({ key }) {
      if (key === 'Escape' && this.open && !this.hasPriorEscapeHandler()) {
        this.$emit('close');
      }
    },
    onKeyCreated(format, signingKey, hideForm) {
      hideForm();
      this.$emit('key-created', { format, signingKey });
    },
    // Evicting makes every list of the keys read again, such as the repository form's. This
    // panel's list sits out (false), as refetchKeys reads it and the modal and focus wait for that.
    keyListsRefresh(format) {
      const { keys, evict } = KEY_ACTIONS[format];

      return {
        update: evict,
        onQueryUpdated: (query) =>
          query === this.$apollo.queries[keys].observer ? false : undefined,
      };
    },
    async refetchKeys(format) {
      const { keys } = KEY_ACTIONS[format];

      try {
        await this.$apollo.queries[keys].refetch();
      } catch {
        this[keys] = null;
      }
    },
    focusIfLost(focus) {
      this.$nextTick(() => {
        if (document.activeElement === document.body) focus();
      });
    },
    cardFor(format) {
      return this.$refs[KEY_ACTIONS[format].card];
    },
    focusAddButtonOrPanel(format) {
      if (!this.cardFor(format)?.focusAddButton()) this.focus();
    },
    dismissActionErrors(format) {
      this.actionErrors[format] = [];
      this.focus();
    },
    async setDefault(format, { id }) {
      if (this.isSettingDefault[format]) return;

      const { setDefaultMutation, setDefaultToast } = KEY_ACTIONS[format];
      const generation = this.actionGeneration;
      this.isSettingDefault[format] = true;
      this.actionErrors[format] = [];

      try {
        const { data } = await this.$apollo.mutate({
          mutation: setDefaultMutation,
          variables: { input: { id } },
          fetchPolicy: fetchPolicies.NO_CACHE,
          ...this.keyListsRefresh(format),
        });
        const { errors = [], signingKey } = data?.setDefaultSigningKey ?? {};

        if (errors.length || !signingKey) {
          this.showSetDefaultErrors(
            format,
            generation,
            errors.length ? errors : [SET_DEFAULT_ERROR],
          );
          return;
        }

        this.$toast.show(sprintf(setDefaultToast, { name: signingKey.name }, false));
        if (!this.isCurrentAction(generation)) {
          this.refetchIfOpen(format);
          return;
        }

        await this.refetchKeys(format);
        if (this.isCurrentAction(generation)) {
          this.focusIfLost(() => this.focusAddButtonOrPanel(format));
        }
      } catch (error) {
        reportError(error);
        this.showSetDefaultErrors(format, generation, [setDefaultErrorMessage(error)]);
      } finally {
        if (this.isCurrentAction(generation)) this.isSettingDefault[format] = false;
      }
    },
    // The reopened panel may have read the keys before this late change landed.
    refetchIfOpen(format) {
      if (this.open) this.refetchKeys(format);
    },
    isCurrentAction(generation) {
      return generation === this.actionGeneration;
    },
    // A late failure has no panel state left to show it in, so it says so in a toast.
    showSetDefaultErrors(format, generation, messages) {
      if (this.isCurrentAction(generation)) {
        this.actionErrors[format] = messages;
      } else {
        this.$toast.show(messages.join(' '));
      }
    },
    showDeleteErrors(generation, messages) {
      if (this.isCurrentAction(generation)) {
        this.deleteErrors = messages;
      } else {
        this.$toast.show(messages.join(' '));
      }
    },
    openDelete(format, target) {
      this.deleteTarget = { ...target, format };
      this.focusAfterDeleteHidden = null;
      this.deleteErrors = [];
      this.actionErrors[format] = [];
      this.showDeleteModal = true;
    },
    closeDeleteModal(focusAfterHidden) {
      this.focusAfterDeleteHidden = focusAfterHidden;
      this.isDeleting = false;
      this.showDeleteModal = false;
    },
    async confirmDelete() {
      if (this.isDeleting) return;

      const { key, index, format } = this.deleteTarget;
      const { keys, pageCursor, deleteMutation, deletedToast, notFoundToast } = KEY_ACTIONS[format];
      const isOnlyRowOfLaterPage =
        this[keys]?.nodes.length === 1 && this[keys].pageInfo.hasPreviousPage;

      const generation = this.actionGeneration;
      this.isDeleting = true;
      this.deleteErrors = [];

      try {
        const { data } = await this.$apollo.mutate({
          mutation: deleteMutation,
          variables: { input: { id: key.id } },
          ...this.keyListsRefresh(format),
        });
        const payload = data?.deleteSigningKey;
        const errors = payload?.errors ?? [];

        if (!payload || errors.length) {
          this.showDeleteErrors(generation, errors.length ? errors : [DELETE_ERROR]);
        } else if (payload.deleted !== true) {
          if (this.isCurrentAction(generation)) this.closeDeleteModal({ lost: true });
          this.$toast.show(sprintf(notFoundToast, { name: key.name }, false));
          if (!this.isCurrentAction(generation)) {
            this.refetchIfOpen(format);
            return;
          }

          await this.refetchKeys(format);
          if (this.isCurrentAction(generation)) this.focusIfLost(this.focus);
        } else {
          this.$toast.show(sprintf(deletedToast, { name: key.name }, false));

          if (!this.isCurrentAction(generation)) {
            this.refetchIfOpen(format);
            return;
          }

          if (isOnlyRowOfLaterPage) {
            this[pageCursor] = {};
            this.closeDeleteModal({ addButton: true });
          } else {
            await this.refetchKeys(format);
            if (this.isCurrentAction(generation)) this.closeDeleteModal({ index });
          }
        }
      } catch (error) {
        reportError(error);
        this.showDeleteErrors(generation, [deleteErrorMessage(error)]);
      } finally {
        if (this.isCurrentAction(generation)) this.isDeleting = false;
      }
    },
    onDeleteModalHidden() {
      const target = this.focusAfterDeleteHidden;
      this.focusAfterDeleteHidden = null;

      if (!target) return;

      // The modal returns focus to the row's toggle on the tick after `hidden`; these run after it.
      if (target.lost) {
        this.focusIfLost(this.focus);
        return;
      }

      const { format } = this.deleteTarget;

      this.$nextTick(() => {
        if (target.addButton) {
          this.focusAddButtonOrPanel(format);
        } else if (!this.cardFor(format)?.focusAfterDelete(target.index)) {
          this.focus();
        }
      });
    },
  },
  REPOSITORY_FORMAT_DEBIAN,
  REPOSITORY_FORMAT_RPM,
};
</script>

<template>
  <mounting-portal v-if="open" mount-to="#contextual-panel-portal" append>
    <dynamic-panel
      ref="panel"
      role="region"
      :aria-labelledby="headingId"
      tabindex="-1"
      data-testid="signing-keys-panel"
      @close="$emit('close')"
    >
      <template #header>
        <h2 :id="headingId" class="panel-header-inner-text gl-m-0">
          {{ s__('ArtifactRegistry|Signing keys') }}
        </h2>
      </template>

      <div class="gl-my-5 gl-flex gl-flex-col gl-gap-5">
        <p class="gl-mb-0" data-testid="signing-keys-description">
          {{
            s__(
              "ArtifactRegistry|Hosted repositories sign their metadata with a key for their format. New hosted repositories use that format's default key.",
            )
          }}
        </p>

        <template v-if="showsCard($options.REPOSITORY_FORMAT_RPM)">
          <errors-alert
            :errors="actionErrors[$options.REPOSITORY_FORMAT_RPM]"
            alert-class=""
            data-testid="signing-keys-action-errors"
            @dismiss="dismissActionErrors($options.REPOSITORY_FORMAT_RPM)"
          />

          <gl-alert v-if="isRpmUnavailable" variant="danger" :dismissible="false">
            {{ s__('ArtifactRegistry|RPM signing keys could not be loaded. Please try again.') }}
          </gl-alert>

          <signing-keys-card
            v-else
            ref="card"
            :title="s__('ArtifactRegistry|RPM')"
            :caption="s__('ArtifactRegistry|RPM signing keys')"
            :empty-text="
              s__(
                'ArtifactRegistry|There are no RPM signing keys yet. Hosted RPM repositories need a signing key.',
              )
            "
            :add-text="s__('ArtifactRegistry|Add RPM key')"
            :signing-keys="rpmSigningKeys"
            :is-loading="isLoadingRpm"
            :pagination-disabled="isFetchingRpm"
            :can-add="canAddKeys"
            :can-delete="canDeleteKeys"
            :start-with-form="formFormat === $options.REPOSITORY_FORMAT_RPM"
            :setting-default="isSettingDefault[$options.REPOSITORY_FORMAT_RPM]"
            @prev="pageCursor = { before: $event }"
            @next="pageCursor = { after: $event }"
            @set-default="setDefault($options.REPOSITORY_FORMAT_RPM, $event)"
            @delete-key="openDelete($options.REPOSITORY_FORMAT_RPM, $event)"
          >
            <template #form="{ hideForm }">
              <signing-key-form
                :format="$options.REPOSITORY_FORMAT_RPM"
                data-testid="rpm-signing-key-form"
                @created="onKeyCreated($options.REPOSITORY_FORMAT_RPM, $event, hideForm)"
                @cancel="hideForm"
              />
            </template>
          </signing-keys-card>
        </template>

        <template v-if="showsCard($options.REPOSITORY_FORMAT_DEBIAN)">
          <errors-alert
            :errors="actionErrors[$options.REPOSITORY_FORMAT_DEBIAN]"
            alert-class=""
            data-testid="debian-signing-keys-action-errors"
            @dismiss="dismissActionErrors($options.REPOSITORY_FORMAT_DEBIAN)"
          />

          <gl-alert
            v-if="isDebianUnavailable"
            variant="danger"
            :dismissible="false"
            data-testid="debian-signing-keys-error"
          >
            {{ s__('ArtifactRegistry|Debian signing keys could not be loaded. Please try again.') }}
          </gl-alert>

          <signing-keys-card
            v-else
            ref="debianCard"
            :title="s__('ArtifactRegistry|Debian')"
            :caption="s__('ArtifactRegistry|Debian signing keys')"
            :empty-text="
              s__(
                'ArtifactRegistry|There are no Debian signing keys yet. Hosted Debian repositories need a signing key.',
              )
            "
            :add-text="s__('ArtifactRegistry|Add Debian key')"
            :signing-keys="debianSigningKeys"
            :is-loading="isLoadingDebian"
            :pagination-disabled="isFetchingDebian"
            :can-add="canAddKeys"
            :can-delete="canDeleteKeys"
            :start-with-form="formFormat === $options.REPOSITORY_FORMAT_DEBIAN"
            :setting-default="isSettingDefault[$options.REPOSITORY_FORMAT_DEBIAN]"
            data-testid="debian-signing-keys-card"
            @prev="debianPageCursor = { before: $event }"
            @next="debianPageCursor = { after: $event }"
            @set-default="setDefault($options.REPOSITORY_FORMAT_DEBIAN, $event)"
            @delete-key="openDelete($options.REPOSITORY_FORMAT_DEBIAN, $event)"
          >
            <template #form="{ hideForm }">
              <signing-key-form
                :format="$options.REPOSITORY_FORMAT_DEBIAN"
                data-testid="debian-signing-key-form"
                @created="onKeyCreated($options.REPOSITORY_FORMAT_DEBIAN, $event, hideForm)"
                @cancel="hideForm"
              />
            </template>
          </signing-keys-card>
        </template>
      </div>

      <signing-key-delete-modal
        v-model="showDeleteModal"
        :signing-key="deleteTarget?.key"
        :loading="isDeleting"
        :errors="deleteErrors"
        :return-focus="deleteTarget?.trigger"
        @confirm="confirmDelete"
        @hidden="onDeleteModalHidden"
      />
    </dynamic-panel>
  </mounting-portal>
</template>
