<script>
import {
  GlAlert,
  GlBadge,
  GlButton,
  GlCollapsibleListbox,
  GlFormGroup,
  GlSkeletonLoader,
  GlSprintf,
  GlTooltipDirective,
} from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { fetchPolicies } from '~/lib/graphql';
import { s__, sprintf } from '~/locale';
import {
  NAMESPACE_PERMISSION_CREATE_REPOSITORY,
  REPOSITORY_FORMAT_DEBIAN,
  REPOSITORY_DETAIL_ROUTE_NAME,
  REPOSITORY_FORMAT_RPM,
  SIGNING_KEY_SELECT_LIMIT,
} from '../../constants';
import getDebianSigningKeysQuery from '../../graphql/queries/get_debian_signing_keys.query.graphql';
import getRpmSigningKeysQuery from '../../graphql/queries/get_rpm_signing_keys.query.graphql';
import { canChangeSigningKeys, permissionAllows } from '../../graphql/utils/permissions';
import SigningKeysPanel from '../signing_keys/signing_keys_panel.vue';
import SigningKeyDisplay from './signing_key_display.vue';

const SHORT_FINGERPRINT_LENGTH = 16;

const FORMATS = {
  [REPOSITORY_FORMAT_RPM]: {
    query: getRpmSigningKeysQuery,
    keysField: 'rpmSigningKeys',
    noKeysMessage: s__(
      'ArtifactRegistry|Hosted RPM repositories need a signing key. Create one to sign the repository metadata.',
    ),
    errorMessage: s__('ArtifactRegistry|Create a signing key before you create an RPM repository.'),
    unavailableMessage: s__(
      'ArtifactRegistry|Signing keys could not be loaded. The repository uses the default RPM signing key, if there is one.',
    ),
    rotationEndMessage: s__(
      'ArtifactRegistry|Hosts must trust both keys during the rotation. It ends when an Artifact Admin removes the secondary key.',
    ),
  },
  [REPOSITORY_FORMAT_DEBIAN]: {
    query: getDebianSigningKeysQuery,
    keysField: 'debianSigningKeys',
    noKeysMessage: s__(
      'ArtifactRegistry|Hosted Debian repositories need a signing key. Create one to sign the repository metadata.',
    ),
    errorMessage: s__(
      'ArtifactRegistry|Create a signing key before you create a Debian repository.',
    ),
    unavailableMessage: s__(
      'ArtifactRegistry|Signing keys could not be loaded. The repository uses the default Debian signing key, if there is one.',
    ),
    rotationEndMessage: s__(
      'ArtifactRegistry|Hosts must trust both keys during the rotation. It ends when an Artifact Admin swaps or removes the keys.',
    ),
  },
};

export default {
  name: 'ArtifactRegistryRepositoryFormSigningKeySection',
  components: {
    GlAlert,
    GlBadge,
    GlButton,
    GlCollapsibleListbox,
    GlFormGroup,
    GlSkeletonLoader,
    GlSprintf,
    SigningKeyDisplay,
    SigningKeysPanel,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  i18n: {
    changeKey: s__('ArtifactRegistry|Change key'),
    keepCurrentKey: s__('ArtifactRegistry|Keep current key'),
  },
  inject: {
    organizationGid: {},
    isRegistryReadOnly: { default: false },
  },
  props: {
    format: {
      type: String,
      required: true,
      validator: (format) => Object.keys(FORMATS).includes(format),
    },
    permissions: {
      type: Object,
      required: false,
      default: null,
    },
    currentKey: {
      type: Object,
      required: false,
      default: null,
      validator: (key) => key === null || (Boolean(key.id) && 'fingerprint' in key),
    },
    permissionsLoadFailed: {
      type: Boolean,
      required: false,
      default: false,
    },
    rotationInProgress: {
      type: Boolean,
      required: false,
      default: false,
    },
    secondaryKey: {
      type: Object,
      required: false,
      default: null,
      validator: (key) => key === null || (Boolean(key.id) && 'fingerprint' in key),
    },
    repositoryName: {
      type: String,
      required: false,
      default: null,
    },
  },
  emits: ['input'],
  data() {
    return {
      labelId: uniqueId('signing-key-label-'),
      toggleId: uniqueId('signing-key-toggle-'),
      errorId: uniqueId('signing-key-error-'),
      signingKeys: undefined,
      selectedKeyId: null,
      changingKey: false,
      failedValidations: 0,
      signingKeysOpen: false,
      addKeyFormat: null,
    };
  },
  apollo: {
    signingKeys: {
      query() {
        return this.formatConfig.query;
      },
      fetchPolicy: fetchPolicies.CACHE_AND_NETWORK,
      variables() {
        return { organizationId: this.organizationGid, first: SIGNING_KEY_SELECT_LIMIT };
      },
      update({ organization }) {
        return organization?.artifactCentral?.[this.formatConfig.keysField] ?? null;
      },
      error() {
        this.signingKeys = null;
      },
      // A failed re-read still carries the previous keys, which `update` re-applies after `error`;
      // this runs last, so the clear sticks.
      result({ error }) {
        if (error) this.signingKeys = null;
      },
    },
  },
  computed: {
    formatConfig() {
      return FORMATS[this.format];
    },
    panelFormats() {
      return [this.format];
    },
    isLoading() {
      return this.$apollo.queries.signingKeys.loading && this.signingKeys === undefined;
    },
    isUnavailable() {
      return !this.isLoading && this.signingKeys === null;
    },
    keys() {
      return this.signingKeys?.nodes;
    },
    isEditing() {
      return this.currentKey !== null;
    },
    canManageKeys() {
      return permissionAllows(this.permissions, NAMESPACE_PERMISSION_CREATE_REPOSITORY);
    },
    isReadOnly() {
      return this.isEditing && (this.rotationInProgress || !this.canManageKeys);
    },
    canChangeKeysNow() {
      return canChangeSigningKeys(this.permissions, {
        isRegistryReadOnly: this.isRegistryReadOnly,
      });
    },
    showsRotationActionsMessage() {
      return this.rotationInProgress && this.canChangeKeysNow;
    },
    showsReadOnlyReason() {
      return this.showsRotationActionsMessage || this.permissionsLoadFailed;
    },
    hasNoKeys() {
      return !this.isEditing && Array.isArray(this.keys) && this.keys.length === 0;
    },
    defaultKey() {
      return this.keys?.find((key) => key.default) ?? null;
    },
    listedCurrentKey() {
      if (!this.isEditing) return null;

      return this.findListedKey(this.currentKey.id);
    },
    availableKeys() {
      const keys = this.keys ?? [];

      if (!this.isEditing || this.listedCurrentKey) return keys;

      const { id, fingerprint } = this.currentKey;
      const name = sprintf(
        s__('ArtifactRegistry|Key ending in %{fingerprint}'),
        { fingerprint: this.shortFingerprint(fingerprint) },
        false,
      );

      return [{ id, name, fingerprint, default: false }, ...keys];
    },
    selectedKey() {
      const findKey = (keyId) => this.availableKeys.find(({ id }) => id === keyId);

      if (this.isEditing) return findKey(this.selectedKeyId) ?? findKey(this.currentKey.id);

      return findKey(this.selectedKeyId) ?? this.defaultKey ?? this.keys?.[0] ?? null;
    },
    baselineKeyId() {
      return this.isEditing ? this.currentKey.id : (this.defaultKey?.id ?? null);
    },
    toggleText() {
      const { name, default: isDefault } = this.selectedKey;

      return isDefault ? sprintf(s__('ArtifactRegistry|%{name} (default)'), { name }, false) : name;
    },
    keyItems() {
      return this.availableKeys.map((key) => ({
        ...key,
        value: key.id,
        text: key.name,
        isCurrent: this.isEditing && key.id === this.currentKey.id,
      }));
    },
    // Artifact Registry picks the default key when a create names none, and an update that
    // names none keeps the stored key.
    signingKeySettings() {
      if (this.isReadOnly || !this.selectedKey || this.selectedKey.id === this.baselineKeyId) {
        return null;
      }

      return { signingKeyId: this.selectedKey.id };
    },
    // On edit the key stays read-only until the viewer asks to change it, because a new
    // key breaks every host that trusts only the old one.
    showsCurrentKeyOnly() {
      return this.isEditing && !this.changingKey;
    },
    // A stored key outside the loaded list has no name, so it gets its own whole sentence.
    changeWarningMessage() {
      return this.listedCurrentKey
        ? s__(
            'ArtifactRegistry|Hosts that trust only %{current} cannot install or update packages until they import %{new} (%{fingerprint}).',
          )
        : s__(
            'ArtifactRegistry|Hosts that trust only the key ending in %{currentFingerprint} cannot install or update packages until they import %{new} (%{fingerprint}).',
          );
    },
    showsBothKeys() {
      return this.rotationInProgress && Boolean(this.secondaryKey);
    },
    showsRotationPointer() {
      return this.isEditing && Boolean(this.repositoryRoute) && this.canChangeKeysNow;
    },
    repositoryRoute() {
      if (!this.repositoryName) return null;

      return { name: REPOSITORY_DETAIL_ROUTE_NAME, params: { id: this.repositoryName } };
    },
    rotationKeys() {
      return [
        {
          label: s__('ArtifactRegistry|Primary signing key'),
          props: this.currentKeyDisplayProps,
        },
        {
          label: s__('ArtifactRegistry|Secondary signing key'),
          props: this.keyDisplayProps(this.secondaryKey),
        },
      ];
    },
    currentKeyDisplayProps() {
      return this.keyDisplayProps(this.currentKey);
    },
    showsChangeWarning() {
      return this.isEditing && this.signingKeySettings !== null;
    },
    showsError() {
      return this.failedValidations > 0 && this.hasNoKeys;
    },
    unavailableMessage() {
      return this.isEditing
        ? s__(
            'ArtifactRegistry|Signing keys could not be loaded. The repository keeps its current key.',
          )
        : this.formatConfig.unavailableMessage;
    },
  },
  watch: {
    hasNoKeys(hasNoKeys, hadNoKeys) {
      if (!hadNoKeys || hasNoKeys) return;

      this.$nextTick(() => {
        if (document.activeElement === document.body) this.focusField();
      });
    },
    signingKeySettings: {
      handler(signingKeySettings) {
        this.$emit('input', signingKeySettings);
      },
      immediate: true,
    },
  },
  methods: {
    findListedKey(id) {
      return this.keys?.find((key) => key.id === id) ?? null;
    },
    keyDisplayProps({ id, fingerprint }) {
      const listed = this.findListedKey(id);

      return { fingerprint, name: listed?.name, isDefault: Boolean(listed?.default) };
    },
    shortFingerprint(fingerprint) {
      return (fingerprint ?? '').slice(-SHORT_FINGERPRINT_LENGTH);
    },
    // eslint-disable-next-line vue/no-unused-properties -- public API
    validate() {
      if (!this.hasNoKeys) return true;

      this.failedValidations += 1;
      return false;
    },
    openSigningKeys() {
      if (this.signingKeysOpen) {
        this.$refs.panel.focus();
        return;
      }

      this.addKeyFormat = this.hasNoKeys ? this.format : null;
      this.signingKeysOpen = true;
    },
    manageSigningKeys() {
      this.$refs.listbox.close();
      this.openSigningKeys();
    },
    closeSigningKeys() {
      if (!this.signingKeysOpen) return;

      this.signingKeysOpen = false;
      this.$nextTick(() => this.focusField());
    },
    focusField() {
      (this.$refs.button?.$el ?? document.getElementById(this.toggleId))?.focus();
    },
    onKeyCreated({ format }) {
      if (format === this.addKeyFormat) this.closeSigningKeys();
    },
    startKeyChange() {
      this.changingKey = true;
      this.$nextTick(() => this.focusField());
    },
    keepCurrentKey() {
      this.selectedKeyId = null;
      this.changingKey = false;
      this.$nextTick(() => this.$refs.changeKeyButton?.$el.focus());
    },
  },
};
</script>

<template>
  <div>
    <gl-form-group :label="s__('ArtifactRegistry|Signing key')" :label-id="labelId">
      <gl-skeleton-loader v-if="isLoading" :lines="2" />

      <template v-else-if="isReadOnly">
        <p v-if="showsReadOnlyReason" class="gl-mb-3" data-testid="signing-key-description">
          <gl-sprintf
            v-if="showsRotationActionsMessage"
            :message="
              s__(
                'ArtifactRegistry|A key rotation is in progress. To swap or remove keys, use More actions on the %{linkStart}repository page%{linkEnd}.',
              )
            "
          >
            <template #link="{ content }">
              <router-link :to="repositoryRoute">{{ content }}</router-link>
            </template>
          </gl-sprintf>
          <template v-else>{{
            s__(
              'ArtifactRegistry|Your permissions could not be loaded, so you cannot change this key.',
            )
          }}</template>
        </p>

        <div
          v-if="showsBothKeys"
          class="gl-flex gl-flex-col gl-gap-4"
          data-testid="signing-key-rotation"
        >
          <div v-for="key in rotationKeys" :key="key.label">
            <span class="gl-mb-1 gl-block gl-text-sm gl-text-subtle">{{ key.label }}</span>
            <signing-key-display v-bind="key.props" />
          </div>
          <p
            v-if="canManageKeys"
            class="gl-mb-0 gl-text-sm gl-text-subtle"
            data-testid="signing-key-rotation-end"
          >
            {{ formatConfig.rotationEndMessage }}
          </p>
        </div>
        <signing-key-display v-else v-bind="currentKeyDisplayProps" />
      </template>

      <template v-else-if="isUnavailable">
        <gl-alert variant="warning" :dismissible="false" data-testid="signing-key-unavailable">
          {{ unavailableMessage }}
        </gl-alert>
        <signing-key-display
          v-if="isEditing"
          class="gl-mt-3"
          :fingerprint="currentKey.fingerprint"
        />
      </template>

      <template v-else>
        <p v-if="hasNoKeys" class="gl-mb-3" data-testid="signing-key-description">
          {{ formatConfig.noKeysMessage }}
        </p>
        <p v-else-if="isEditing" class="gl-mb-3" data-testid="signing-key-description">
          {{ s__('ArtifactRegistry|Hosts use this key to verify the repository metadata.') }}
        </p>
        <p v-else class="gl-mb-3" data-testid="signing-key-description">
          {{
            s__(
              'ArtifactRegistry|Hosts use this key to verify the repository metadata. New repositories use the default key unless you choose another.',
            )
          }}
        </p>

        <p
          v-if="showsError"
          :id="errorId"
          :key="failedValidations"
          class="gl-mb-3 gl-text-danger"
          role="alert"
          data-testid="signing-key-error"
        >
          {{ formatConfig.errorMessage }}
        </p>

        <div v-if="showsCurrentKeyOnly" class="gl-flex gl-items-start gl-gap-3">
          <signing-key-display v-bind="currentKeyDisplayProps" class="gl-min-w-0" />
          <gl-button
            ref="changeKeyButton"
            v-gl-tooltip
            icon="pencil"
            :title="$options.i18n.changeKey"
            :aria-label="$options.i18n.changeKey"
            data-testid="signing-key-change"
            @click="startKeyChange"
          />
        </div>

        <div v-else-if="selectedKey" class="gl-flex gl-max-w-full gl-items-center gl-gap-3">
          <gl-collapsible-listbox
            ref="listbox"
            class="gl-min-w-0"
            toggle-class="gl-max-w-full"
            :items="keyItems"
            :selected="selectedKey.id"
            :toggle-text="toggleText"
            :toggle-id="toggleId"
            :toggle-aria-labelled-by="`${labelId} ${toggleId}`"
            data-testid="signing-key-select"
            @select="selectedKeyId = $event"
          >
            <template #list-item="{ item }">
              <span class="gl-flex gl-flex-col gl-gap-1" data-testid="signing-key-option">
                <span>
                  {{ item.name }}
                  <gl-badge v-if="item.default" class="gl-ml-2">
                    {{ s__('ArtifactRegistry|Default') }}
                  </gl-badge>
                  <gl-badge v-if="item.isCurrent" class="gl-ml-2" variant="info">
                    {{ s__('ArtifactRegistry|Current') }}
                  </gl-badge>
                </span>
                <span class="gl-font-monospace gl-text-sm gl-text-subtle">
                  {{ shortFingerprint(item.fingerprint) }}
                </span>
              </span>
            </template>

            <template #footer>
              <div class="gl-border-t gl-p-2">
                <gl-button
                  category="tertiary"
                  block
                  class="!gl-justify-start"
                  data-testid="signing-key-manage"
                  @click="manageSigningKeys"
                >
                  {{ s__('ArtifactRegistry|Manage signing keys') }}
                </gl-button>
              </div>
            </template>
          </gl-collapsible-listbox>
          <gl-button
            v-if="isEditing"
            v-gl-tooltip
            icon="go-back"
            :title="$options.i18n.keepCurrentKey"
            :aria-label="$options.i18n.keepCurrentKey"
            data-testid="signing-key-keep"
            @click="keepCurrentKey"
          />
        </div>

        <gl-button
          v-else-if="hasNoKeys && !isRegistryReadOnly"
          ref="button"
          :aria-describedby="showsError ? errorId : null"
          data-testid="signing-key-button"
          @click="openSigningKeys"
        >
          {{ s__('ArtifactRegistry|Create signing key') }}
        </gl-button>

        <gl-alert
          v-if="showsChangeWarning"
          variant="warning"
          :dismissible="false"
          class="gl-mt-3"
          data-testid="signing-key-change-warning"
        >
          <gl-sprintf :message="changeWarningMessage">
            <template #current>
              <strong>{{ listedCurrentKey.name }}</strong>
            </template>
            <template #currentFingerprint>
              <span class="gl-font-monospace">{{ shortFingerprint(currentKey.fingerprint) }}</span>
            </template>
            <template #new>
              <strong>{{ selectedKey.name }}</strong>
            </template>
            <template #fingerprint>
              <span class="gl-font-monospace">{{ shortFingerprint(selectedKey.fingerprint) }}</span>
            </template>
          </gl-sprintf>
        </gl-alert>

        <p
          v-if="showsRotationPointer"
          class="gl-mb-0 gl-mt-3 gl-text-sm gl-text-subtle"
          data-testid="signing-key-rotation-pointer"
        >
          <gl-sprintf
            :message="
              s__(
                'ArtifactRegistry|To change keys with no host outage, rotate the key from More actions on the %{linkStart}repository page%{linkEnd}.',
              )
            "
          >
            <template #link="{ content }">
              <router-link :to="repositoryRoute">{{ content }}</router-link>
            </template>
          </gl-sprintf>
        </p>
      </template>
    </gl-form-group>

    <signing-keys-panel
      ref="panel"
      :open="signingKeysOpen"
      :permissions="permissions"
      :add-key-format="addKeyFormat"
      :formats="panelFormats"
      @close="closeSigningKeys"
      @key-created="onKeyCreated"
    />
  </div>
</template>
