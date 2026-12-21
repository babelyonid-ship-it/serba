<script>
import {
  GlAlert,
  GlButton,
  GlCollapsibleListbox,
  GlEmptyState,
  GlFormGroup,
  GlSkeletonLoader,
  GlToastMixin,
} from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { fetchPolicies } from '~/lib/graphql';
import { s__ } from '~/locale';
import ErrorsAlert from '~/vue_shared/components/errors_alert.vue';
import InstructionsDrawer from '../../components/instructions_drawer.vue';
import {
  REPOSITORIES_LIST_ROUTE_NAME,
  REPOSITORY_FORMAT_DEBIAN,
  REPOSITORY_FORMAT_RPM,
  REPOSITORY_FORMAT_SIGNING_KEYS,
  SIGNING_KEY_SELECT_LIMIT,
} from '../../constants';
import updateRepositoryMutation from '../../graphql/mutations/update_repository.mutation.graphql';
import { rereadRepositoryDetails } from '../../graphql/utils/cache_update';
import getDebianSigningKeysQuery from '../../graphql/queries/get_debian_signing_keys.query.graphql';
import getRpmSigningKeysQuery from '../../graphql/queries/get_rpm_signing_keys.query.graphql';
import { reportError, shortFingerprint } from '../signing_keys/utils';

const KEY_QUERIES = {
  [REPOSITORY_FORMAT_RPM]: { query: getRpmSigningKeysQuery, keysField: 'rpmSigningKeys' },
  [REPOSITORY_FORMAT_DEBIAN]: { query: getDebianSigningKeysQuery, keysField: 'debianSigningKeys' },
};

export default {
  name: 'ArtifactRegistrySigningKeyRotationDrawer',
  components: {
    ErrorsAlert,
    GlAlert,
    GlButton,
    GlCollapsibleListbox,
    GlEmptyState,
    GlFormGroup,
    GlSkeletonLoader,
    InstructionsDrawer,
  },
  mixins: [GlToastMixin],
  inject: {
    organizationGid: {},
  },
  props: {
    open: {
      type: Boolean,
      required: true,
    },
    repository: {
      type: Object,
      required: true,
    },
    currentKeyId: {
      type: String,
      required: true,
    },
  },
  emits: ['close', 'started'],
  data() {
    return {
      labelId: uniqueId('signing-key-rotation-label-'),
      toggleId: uniqueId('signing-key-rotation-toggle-'),
      signingKeys: undefined,
      selectedKeyId: null,
      starting: false,
      errors: [],
      openGeneration: 0,
    };
  },
  apollo: {
    signingKeys: {
      query() {
        return this.keyQuery.query;
      },
      fetchPolicy: fetchPolicies.CACHE_AND_NETWORK,
      variables() {
        return { organizationId: this.organizationGid, first: SIGNING_KEY_SELECT_LIMIT };
      },
      skip() {
        return !this.open;
      },
      update({ organization }) {
        return organization?.artifactCentral?.[this.keyQuery.keysField]?.nodes ?? null;
      },
      error() {
        this.signingKeys = null;
      },
      // A failed re-read hands `update` the earlier keys after `error`; this runs last.
      result({ error }) {
        if (error) this.signingKeys = null;
      },
    },
  },
  computed: {
    keyQuery() {
      return KEY_QUERIES[this.repository.format];
    },
    isLoading() {
      return this.$apollo.queries.signingKeys.loading && !Array.isArray(this.signingKeys);
    },
    isUnavailable() {
      return !this.isLoading && this.signingKeys === null;
    },
    candidates() {
      return (this.signingKeys ?? []).filter(({ id }) => id !== this.currentKeyId);
    },
    hasNoCandidates() {
      return Array.isArray(this.signingKeys) && this.candidates.length === 0;
    },
    selectedKey() {
      return this.candidates.find(({ id }) => id === this.selectedKeyId) ?? this.candidates[0];
    },
    repositoriesPath() {
      return this.$router.resolve({ name: REPOSITORIES_LIST_ROUTE_NAME }).href;
    },
    keyItems() {
      return this.candidates.map((key) => ({ ...key, value: key.id, text: key.name }));
    },
  },
  watch: {
    open(open) {
      if (open) return;

      this.openGeneration += 1;
      this.selectedKeyId = null;
      this.dismissErrors();
    },
  },
  methods: {
    shortFingerprint,
    dismissErrors() {
      this.errors = [];
    },
    // A failure that lands after the drawer closed has nowhere to show, so it goes to a toast.
    showErrors(errors, generation) {
      if (generation === this.openGeneration) {
        this.errors = errors;
      } else {
        this.$toast.show(errors.join(' '));
      }
    },
    async startRotation() {
      if (this.starting || !this.selectedKey) return;

      this.dismissErrors();
      this.starting = true;
      const generation = this.openGeneration;

      const { settingsField } = REPOSITORY_FORMAT_SIGNING_KEYS[this.repository.format];

      try {
        const { data } = await this.$apollo.mutate({
          mutation: updateRepositoryMutation,
          variables: {
            input: {
              name: this.repository.name,
              [settingsField]: { secondarySigningKeyId: this.selectedKey.id },
            },
          },
        });

        const { errors } = data.updateRepository;

        if (errors.length) {
          this.showErrors(errors, generation);
          return;
        }

        await rereadRepositoryDetails(this.$apollo.getClient());
        this.$toast.show(s__('ArtifactRegistry|Key rotation started.'));
        this.$emit('started');
      } catch (error) {
        reportError(error);
        this.showErrors(
          [s__('ArtifactRegistry|The key rotation could not be started. Please try again.')],
          generation,
        );
      } finally {
        this.starting = false;
      }
    },
  },
};
</script>

<template>
  <instructions-drawer
    :title="s__('ArtifactRegistry|Rotate signing key')"
    :open="open"
    @close="$emit('close')"
  >
    <div class="gl-flex gl-flex-col gl-gap-5" data-testid="signing-key-rotation-drawer">
      <p class="gl-mb-0" data-testid="signing-key-rotation-description">
        {{
          s__(
            'ArtifactRegistry|Change keys with no host outage. The key URL serves both keys first, so hosts can trust the new key before the registry signs with it.',
          )
        }}
      </p>

      <errors-alert
        :errors="errors"
        alert-class=""
        data-testid="signing-key-rotation-errors"
        @dismiss="dismissErrors"
      />

      <gl-skeleton-loader v-if="isLoading" :lines="2" data-testid="signing-key-rotation-loading" />

      <gl-alert
        v-else-if="isUnavailable"
        variant="danger"
        :dismissible="false"
        data-testid="signing-key-rotation-unavailable"
      >
        {{ s__('ArtifactRegistry|Signing keys could not be loaded. Please try again.') }}
      </gl-alert>

      <gl-empty-state
        v-else-if="hasNoCandidates"
        compact
        :header-level="3"
        :title="s__('ArtifactRegistry|No other signing key')"
        :description="
          s__(
            'ArtifactRegistry|To rotate, you need a second signing key for this format. Create one from Signing keys on the Repositories page, then come back to start the rotation.',
          )
        "
        :primary-button-text="s__('ArtifactRegistry|Go to Repositories')"
        :primary-button-link="repositoriesPath"
        data-testid="signing-key-rotation-empty"
      />

      <template v-else>
        <gl-form-group
          :label="s__('ArtifactRegistry|New signing key')"
          :label-id="labelId"
          :description="
            s__('ArtifactRegistry|Signing keys for this format, except the current key.')
          "
          class="gl-mb-0"
        >
          <gl-collapsible-listbox
            block
            :items="keyItems"
            :selected="selectedKey.id"
            :toggle-text="selectedKey.name"
            :toggle-id="toggleId"
            :toggle-aria-labelled-by="`${labelId} ${toggleId}`"
            data-testid="signing-key-rotation-select"
            @select="selectedKeyId = $event"
          >
            <template #list-item="{ item }">
              <span class="gl-flex gl-flex-col gl-gap-1">
                <span>{{ item.name }}</span>
                <span class="gl-font-monospace gl-text-sm gl-text-subtle">
                  {{ shortFingerprint(item.fingerprint) }}
                </span>
              </span>
            </template>
          </gl-collapsible-listbox>
        </gl-form-group>

        <p class="gl-mb-0 gl-text-sm gl-text-subtle" data-testid="signing-key-rotation-next">
          {{
            s__(
              'ArtifactRegistry|After you start, ask every host to import the key URL again so it trusts both keys.',
            )
          }}
        </p>

        <div class="gl-flex gl-gap-3">
          <gl-button
            variant="confirm"
            :loading="starting"
            data-testid="signing-key-rotation-start"
            @click="startRotation"
          >
            {{ s__('ArtifactRegistry|Start rotation') }}
          </gl-button>
          <gl-button
            :disabled="starting"
            data-testid="signing-key-rotation-cancel"
            @click="$emit('close')"
          >
            {{ __('Cancel') }}
          </gl-button>
        </div>
      </template>
    </div>
  </instructions-drawer>
</template>
