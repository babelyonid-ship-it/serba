<script>
import { GlAlert, GlFormGroup, GlFormRadio, GlFormRadioGroup } from '@gitlab/ui';
import { union } from 'lodash-es';
import { s__ } from '~/locale';
import { scrollToElement } from '~/lib/utils/scroll_utils';
import GranularPermissionsSelector from '~/vue_shared/access_tokens/components/granular_permissions_selector.vue';
import {
  ACCESS_SCOPES,
  ACCESS_SELECTED_MEMBERSHIPS_ENUM,
} from '~/vue_shared/access_tokens/constants';
import { emptyByScope } from '~/vue_shared/access_tokens/utils';
import {
  GRANULAR_SCOPES_INPUT_PREFIX,
  KEEP_GRANULAR_SCOPES_INPUT_NAME,
  NAMESPACE_ACCESS_OPTIONS,
  SCOPE_KEY_BY_ACCESS_LEVEL,
} from '../constants';
import { scopeInputsSignature } from '../utils';
import GroupHierarchyNamespaceSelector from './group_hierarchy_namespace_selector.vue';
import InstanceNamespaceSelector from './instance_namespace_selector.vue';
import UserNamespaceSelector from './user_namespace_selector.vue';

const NAMESPACE_ACCESS_LEVELS = NAMESPACE_ACCESS_OPTIONS.map(({ value }) => value);

export default {
  name: 'GranularScopesPicker',
  KEEP_GRANULAR_SCOPES_INPUT_NAME,
  components: {
    GlAlert,
    GlFormGroup,
    GlFormRadio,
    GlFormRadioGroup,
    GranularPermissionsSelector,
    GroupHierarchyNamespaceSelector,
    InstanceNamespaceSelector,
    UserNamespaceSelector,
  },
  props: {
    allowedAccessLevels: {
      type: Array,
      required: true,
    },
    initialScopes: {
      type: Array,
      required: false,
      default: () => [],
    },
    // Set for a group-owned application, whose groups and projects come from the group's hierarchy.
    // A user-owned application searches the user's memberships instead.
    groupFullPath: {
      type: String,
      required: false,
      default: null,
    },
    groupName: {
      type: String,
      required: false,
      default: null,
    },
    // An instance application has no owner, so any group or project can be selected
    instanceWide: {
      type: Boolean,
      required: false,
      default: false,
    },
    // The initial scopes are the application's declared set, which a save keeps until the picker changes
    keepsDeclaredSet: {
      type: Boolean,
      required: false,
      default: false,
    },
    // The declared set has levels or per-group permissions that the picker merges when it loads them
    declaredSetUnrepresentable: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  data() {
    const selectedPermissions = emptyByScope();

    this.initialScopes.forEach(({ access, permissions = [] }) => {
      const key = SCOPE_KEY_BY_ACCESS_LEVEL[access];
      // The picker holds one permission list per scope key, so levels that share a key merge
      if (key) selectedPermissions[key] = union(selectedPermissions[key], permissions);
    });

    const allowedNamespaceAccess = NAMESPACE_ACCESS_LEVELS.filter((level) =>
      this.allowedAccessLevels.includes(level),
    );
    // A set declared through the API can use several of these levels: the widest one keeps what it reaches
    const declaredNamespaceAccess = allowedNamespaceAccess.find((level) =>
      this.initialScopes.some(({ access }) => access === level),
    );
    const onlyNamespaceAccess =
      allowedNamespaceAccess.length === 1 ? allowedNamespaceAccess[0] : null;

    const selectedMemberships = this.initialScopes.find(
      ({ access }) => access === ACCESS_SELECTED_MEMBERSHIPS_ENUM,
    );

    return {
      selectedPermissions,
      namespaceAccess: declaredNamespaceAccess || onlyNamespaceAccess,
      selectedNamespaces: [...(selectedMemberships?.namespaces ?? [])],
      formEl: null,
      submitAttempted: false,
      initialScopeInputsSignature: null,
    };
  },
  computed: {
    keepDeclaredSet() {
      // Undoing every change counts as unchanged, so a round trip never replaces a set the form cannot show
      return (
        this.keepsDeclaredSet &&
        scopeInputsSignature(this.scopeInputs) === this.initialScopeInputsSignature
      );
    },
    scopes() {
      const keys = this.allowedAccessLevels.map((level) => SCOPE_KEY_BY_ACCESS_LEVEL[level]);

      return ACCESS_SCOPES.filter(({ key }) => keys.includes(key));
    },
    namespaceAccessOptions() {
      return NAMESPACE_ACCESS_OPTIONS.filter(({ value }) =>
        this.allowedAccessLevels.includes(value),
      );
    },
    showNamespaceAccess() {
      return this.namespaceAccessOptions.length > 1;
    },
    showNamespaceSelector() {
      return this.namespaceAccess === ACCESS_SELECTED_MEMBERSHIPS_ENUM;
    },
    namespacePermissions() {
      return this.selectedPermissions[SCOPE_KEY_BY_ACCESS_LEVEL[ACCESS_SELECTED_MEMBERSHIPS_ENUM]];
    },
    missingNamespaces() {
      return (
        this.showNamespaceSelector &&
        this.namespacePermissions?.length > 0 &&
        !this.selectedNamespaces.length
      );
    },
    // scopeInputs drops a scope without permissions, so its groups and projects would be lost
    missingNamespacePermissions() {
      return (
        this.showNamespaceSelector &&
        this.selectedNamespaces.length > 0 &&
        !this.namespacePermissions?.length
      );
    },
    missingNamespaceAccess() {
      return this.namespacePermissions?.length > 0 && !this.namespaceAccess;
    },
    namespaceAccessError() {
      return this.submitAttempted && this.missingNamespaceAccess
        ? s__('AccessTokens|Set group and project access.')
        : '';
    },
    namespaceError() {
      return this.submitAttempted && this.missingNamespaces
        ? s__('AccessTokens|At least one group or project is required.')
        : '';
    },
    permissionsError() {
      return this.submitAttempted && this.missingNamespacePermissions
        ? s__(
            'OAuthApplication|Selected groups and projects require at least one group and project permission.',
          )
        : '';
    },
    scopeInputs() {
      return this.allowedAccessLevels.flatMap((access) => {
        if (NAMESPACE_ACCESS_LEVELS.includes(access) && access !== this.namespaceAccess) return [];

        const permissions = this.selectedPermissions[SCOPE_KEY_BY_ACCESS_LEVEL[access]] || [];

        if (!permissions.length) return [];

        const scope = { access, permissions };

        if (access === ACCESS_SELECTED_MEMBERSHIPS_ENUM) {
          scope.resourceIds = this.selectedNamespaces.map(({ id }) => id);
        }

        return [scope];
      });
    },
  },
  created() {
    this.initialScopeInputsSignature = scopeInputsSignature(this.scopeInputs);
  },
  mounted() {
    this.formEl = this.$el.closest('form');
    this.formEl?.addEventListener('submit', this.validateBeforeSubmit);
  },
  beforeUnmount() {
    this.formEl?.removeEventListener('submit', this.validateBeforeSubmit);
  },
  methods: {
    validateBeforeSubmit(event) {
      if (this.keepDeclaredSet) return;

      this.submitAttempted = true;

      const invalidSelector = this.invalidSelector();
      if (!invalidSelector) return;

      event.preventDefault();
      // Keeps rails-ujs from disabling the submit button for a submission that never happens
      event.stopPropagation();

      scrollToElement(invalidSelector.$el, { behavior: 'smooth', offset: -100 });
      // Focus would otherwise stay on the submit button, away from the field to fix
      invalidSelector.$el.querySelector('button, input')?.focus({ preventScroll: true });
    },
    setSelectedNamespaces(value) {
      this.selectedNamespaces = value;
    },
    setSelectedPermissions(value) {
      this.selectedPermissions = value;
    },
    invalidSelector() {
      if (this.missingNamespaceAccess) return this.$refs.namespaceAccess;
      if (this.missingNamespaces) return this.$refs.namespaceSelector;
      if (this.missingNamespacePermissions) return this.$refs.permissionsSelector;

      return null;
    },
    inputName(index, field) {
      return `${GRANULAR_SCOPES_INPUT_PREFIX}[${index}][${field}]`;
    },
    listInputName(index, field) {
      return `${this.inputName(index, field)}[]`;
    },
  },
};
</script>

<template>
  <gl-form-group
    :label="s__('OAuthApplication|Fine-grained permissions')"
    :label-description="
      s__(
        'OAuthApplication|Tokens for this application can use only the permissions you select here, and only within what each user can already access. Leave everything cleared to keep a legacy application.',
      )
    "
  >
    <gl-alert
      v-if="keepsDeclaredSet && declaredSetUnrepresentable"
      variant="warning"
      :dismissible="false"
      class="gl-mb-5"
      data-testid="unrepresentable-set-alert"
    >
      {{
        s__(
          'OAuthApplication|These permissions were set through the API, and this form cannot show all of them. If you change them here, the permissions you save replace them.',
        )
      }}
    </gl-alert>

    <gl-form-group
      v-if="showNamespaceAccess"
      ref="namespaceAccess"
      :label="s__('AccessTokens|Group and project access')"
      :label-description="s__('AccessTokens|Required only if you add group and project resources.')"
      :invalid-feedback="namespaceAccessError"
      :state="!namespaceAccessError"
    >
      <gl-form-radio-group v-model="namespaceAccess">
        <gl-form-radio
          v-for="option in namespaceAccessOptions"
          :key="option.value"
          :value="option.value"
        >
          {{ option.text }}
          <template v-if="option.helpText" #help>{{ option.helpText }}</template>
        </gl-form-radio>
      </gl-form-radio-group>
    </gl-form-group>

    <template v-if="showNamespaceSelector">
      <instance-namespace-selector
        v-if="instanceWide"
        ref="namespaceSelector"
        :value="selectedNamespaces"
        :error="namespaceError"
        class="gl-mb-5"
        @input="setSelectedNamespaces"
      />
      <group-hierarchy-namespace-selector
        v-else-if="groupFullPath"
        ref="namespaceSelector"
        :value="selectedNamespaces"
        :group-full-path="groupFullPath"
        :group-name="groupName"
        :error="namespaceError"
        class="gl-mb-5"
        @input="setSelectedNamespaces"
      />
      <user-namespace-selector
        v-else
        ref="namespaceSelector"
        :value="selectedNamespaces"
        :error="namespaceError"
        class="gl-mb-5"
        @input="setSelectedNamespaces"
      />
    </template>

    <granular-permissions-selector
      ref="permissionsSelector"
      :scopes="scopes"
      :value="selectedPermissions"
      :error="permissionsError"
      @input="setSelectedPermissions"
    />

    <p class="gl-mb-0 gl-mt-3 gl-text-sm gl-text-subtle">
      {{
        s__(
          'OAuthApplication|Tokens can use the GitLab MCP server only when the set grants execute_mcp_tool.',
        )
      }}
    </p>

    <input
      v-if="keepDeclaredSet"
      type="hidden"
      :name="$options.KEEP_GRANULAR_SCOPES_INPUT_NAME"
      value="true"
    />
    <div v-for="(scope, index) in scopeInputs" v-else :key="scope.access">
      <!-- authn_oauth_application[granular_scopes][0][access] -->
      <input type="hidden" :name="inputName(index, 'access')" :value="scope.access" />
      <!-- authn_oauth_application[granular_scopes][0][permissions][] -->
      <input
        v-for="name in scope.permissions"
        :key="name"
        type="hidden"
        :name="listInputName(index, 'permissions')"
        :value="name"
      />
      <!-- authn_oauth_application[granular_scopes][0][resource_ids][] -->
      <input
        v-for="id in scope.resourceIds"
        :key="id"
        type="hidden"
        :name="listInputName(index, 'resource_ids')"
        :value="id"
      />
    </div>
  </gl-form-group>
</template>
