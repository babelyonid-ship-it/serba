<script>
import {
  GlAvatarLabeled,
  GlCollapsibleListbox,
  GlFormCheckbox,
  GlDatepicker,
  GlForm,
  GlFormGroup,
  GlIcon,
  GlModal,
  GlToastMixin,
  GlTooltipDirective,
} from '@gitlab/ui';
import { debounce } from 'lodash-es';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { DEFAULT_DEBOUNCE_AND_THROTTLE_MS } from '~/lib/utils/constants';
import { createAlert } from '~/alert';
import { formatGraphQLError } from 'ee/ci/secrets/utils';
import { getDateInFuture, toISODateFormat } from '~/lib/utils/datetime_utility';
import {
  ACCESS_LEVEL_NO_ACCESS_INTEGER,
  ACCESS_LEVEL_MINIMAL_ACCESS_INTEGER,
  ACCESS_LEVEL_GUEST_INTEGER,
  ACCESS_LEVEL_PLANNER_INTEGER,
  ACCESS_LEVEL_OWNER_INTEGER,
  ACCESS_LEVEL_REPORTER_STRING,
  ACCESS_LEVEL_DEVELOPER_STRING,
  ACCESS_LEVEL_MAINTAINER_STRING,
  ACCESS_LEVEL_OWNER_STRING,
  BASE_ROLES,
} from '~/access_level/constants';
import { __, s__ } from '~/locale';
import { SECRETS_MANAGER_PERMISSIONS_CONTEXT_CONFIG } from '../context_config';
import {
  PERMISSION_CATEGORY_ROLE,
  PERMISSION_CATEGORY_USER,
  ALERT_CONTAINER_SELECTOR,
  SCOPE_LABELS,
} from '../constants';

const defaultActions = () => ({
  read: true,
  read_value: false,
  create: false,
  update: false,
  delete: false,
});

export default {
  name: 'SecretsManagerPermissionsModal',
  components: {
    GlAvatarLabeled,
    GlCollapsibleListbox,
    GlFormCheckbox,
    GlDatepicker,
    GlForm,
    GlFormGroup,
    GlIcon,
    GlModal,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  mixins: [GlToastMixin],
  props: {
    permissionCategory: {
      type: String,
      required: false,
      default: null,
    },
    fullPath: {
      type: String,
      required: true,
    },
    context: {
      type: String,
      required: true,
    },
  },
  emits: ['hide', 'refetch'],
  data() {
    return {
      expiration: null,
      isListboxLoading: false,
      isSubmitting: false,
      listboxItems: [],
      principal: null,
      actions: defaultActions(),
      selectedListboxItem: '',
    };
  },
  computed: {
    contextConfig() {
      return SECRETS_MANAGER_PERMISSIONS_CONTEXT_CONFIG[this.context];
    },
    isCategoryUser() {
      return this.permissionCategory === PERMISSION_CATEGORY_USER;
    },
    isCategoryRole() {
      return this.permissionCategory === PERMISSION_CATEGORY_ROLE;
    },
    isSubmittable() {
      const hasPrincipal = this.principal !== null;
      return hasPrincipal && this.actions.read && this.selectedActions.length > 0;
    },
    listboxToggleText() {
      if (!this.principal) {
        return __('Select');
      }

      if (this.isCategoryUser) {
        return this.principal.name;
      }

      return this.principal.text;
    },
    minExpirationDate() {
      const today = new Date();
      return getDateInFuture(today, 1);
    },
    modalOptions() {
      return {
        actionPrimary: {
          text: __('Add'),
          attributes: {
            disabled: !this.isSubmittable,
            loading: this.isSubmitting,
            variant: 'confirm',
          },
        },
        actionSecondary: {
          text: __('Cancel'),
          attributes: {
            variant: 'default',
          },
        },
      };
    },
    modalTitle() {
      if (this.isCategoryUser) {
        return __('Add user');
      }

      return __('Add role');
    },
    rolesList() {
      const excludedRoles = [
        ACCESS_LEVEL_NO_ACCESS_INTEGER,
        ACCESS_LEVEL_MINIMAL_ACCESS_INTEGER,
        ACCESS_LEVEL_GUEST_INTEGER,
        ACCESS_LEVEL_PLANNER_INTEGER,
        ACCESS_LEVEL_OWNER_INTEGER,
      ];

      return BASE_ROLES.filter((role) => !excludedRoles.includes(role.accessLevel));
    },
    selectedActions() {
      return Object.keys(this.actions)
        .filter((action) => this.actions[action])
        .map((action) => action.toUpperCase());
    },
  },
  methods: {
    async createPermission() {
      this.isSubmitting = true;

      try {
        const principal = {
          type: this.permissionCategory,
        };

        if (this.isCategoryRole) {
          principal.id = this.principal.accessLevel;
        } else {
          principal.id = getIdFromGraphQLId(this.principal.id);
        }

        const { data } = await this.$apollo.mutate({
          mutation: this.contextConfig.createPermission.mutation,
          variables: {
            fullPath: this.fullPath,
            principal,
            actions: this.selectedActions,
            expiredAt: this.expiration ? toISODateFormat(this.expiration) : null,
          },
          context: { featureCategory: 'secrets_management' },
        });

        const error = data?.secretsPermissionUpdate?.errors[0];
        if (error) {
          createAlert({
            message: error,
            containerSelector: ALERT_CONTAINER_SELECTOR,
          });
          return;
        }

        this.$emit('refetch');
        this.$toast.show(
          s__('SecretsManagerPermissions|Secrets manager permissions were successfully updated.'),
        );
      } catch (e) {
        createAlert({
          message: formatGraphQLError(
            e.message,
            s__(
              'SecretsManagerPermissions|Failed to create secrets manager permission. Please try again.',
            ),
          ),
          captureError: true,
          error: e,
          containerSelector: ALERT_CONTAINER_SELECTOR,
        });
      } finally {
        this.hideModal();
        this.isSubmitting = false;
      }
    },
    debouncedSearchListbox: debounce(function debouncedSearch(search) {
      this.searchListbox(search);
    }, DEFAULT_DEBOUNCE_AND_THROTTLE_MS),
    transformMemberToListboxItem(member) {
      const { user } = member;
      return {
        text: user.name,
        value: user.username,
        name: user.name,
        username: user.username,
        avatarUrl: user.avatarUrl,
        id: user.id,
      };
    },
    async searchListbox(search) {
      try {
        this.isListboxLoading = true;

        const { data } = await this.$apollo.query({
          query: this.contextConfig.searchMembers.query,
          variables: {
            fullPath: this.fullPath,
            search: search || '',
            accessLevels: [
              ACCESS_LEVEL_REPORTER_STRING,
              ACCESS_LEVEL_DEVELOPER_STRING,
              ACCESS_LEVEL_MAINTAINER_STRING,
              ACCESS_LEVEL_OWNER_STRING,
            ],
            relations: this.contextConfig.searchMembers.relations,
          },
          context: { featureCategory: 'secrets_management' },
        });

        const members = this.contextConfig.searchMembers.lookup(data);
        this.listboxItems = members.nodes.map(this.transformMemberToListboxItem);
      } catch (e) {
        createAlert({
          message: __('An error occurred while fetching. Please try again.'),
          captureError: true,
          error: e,
          containerSelector: ALERT_CONTAINER_SELECTOR,
        });
      } finally {
        this.isListboxLoading = false;
      }
    },
    selectListboxItem(listboxItem) {
      this.selectedListboxItem = listboxItem;
      const sourceList = this.isCategoryRole ? this.rolesList : this.listboxItems;
      [this.principal] = sourceList.filter((item) => item.value === listboxItem);
    },
    hideModal() {
      this.listboxItems = [];
      this.principal = null;
      this.expiration = null;
      this.selectedListboxItem = '';
      this.actions = defaultActions();

      this.$emit('hide');
    },
  },
  datePlaceholder: 'YYYY-MM-DD',
  SCOPE_LABELS,
  i18n: {
    readDetailsTooltip: s__('SecretsManagerPermissions|Required to select any other scope.'),
  },
};
</script>

<template>
  <gl-modal
    :visible="permissionCategory !== null"
    :title="modalTitle"
    :action-primary="modalOptions.actionPrimary"
    :action-secondary="modalOptions.actionSecondary"
    modal-id="secrets-manager-permissions-modal"
    @primary.prevent="createPermission"
    @secondary="hideModal"
    @canceled="hideModal"
    @hidden="hideModal"
  >
    <gl-form>
      <gl-form-group
        v-if="isCategoryUser"
        label-for="secret-permission-principal"
        :label="__('Username or name')"
      >
        <gl-collapsible-listbox
          id="secret-permission-principal"
          :items="listboxItems"
          :selected="selectedListboxItem"
          :toggle-text="listboxToggleText"
          :search-placeholder="__('Search users...')"
          :searching="isListboxLoading"
          searchable
          block
          fluid-width
          is-check-centered
          @select="selectListboxItem"
          @search="debouncedSearchListbox"
          @shown="searchListbox"
        >
          <template #list-item="{ item }">
            <gl-avatar-labeled
              :label="item.name"
              :sub-label="item.username"
              :src="item.avatarUrl"
              :entity-name="item.name"
              :size="32"
            />
          </template>
        </gl-collapsible-listbox>
      </gl-form-group>
      <gl-form-group
        v-else-if="isCategoryRole"
        label-for="secret-permission-principal"
        :label="__('Role')"
      >
        <gl-collapsible-listbox
          id="secret-permission-principal"
          :items="rolesList"
          :selected="selectedListboxItem"
          :toggle-text="listboxToggleText"
          block
          fluid-width
          is-check-centered
          @select="selectListboxItem"
        />
      </gl-form-group>
      <gl-form-group label-for="secret-permission-expiration" :label="__('Access expiration date')">
        <gl-datepicker
          id="secret-expiration"
          v-model="expiration"
          optional
          :placeholder="$options.datePlaceholder"
          :min-date="minExpirationDate"
        />
      </gl-form-group>
      <gl-form-group
        :label="__('Scopes')"
        :label-description="
          s__(
            'SecretsManagerPermissions|Select the access scopes to grant to this user for GitLab Secrets Manager and related API endpoints.',
          )
        "
      >
        <gl-form-checkbox
          v-model="actions.read"
          data-testid="read-metadata-checkbox"
          class="-gl-mb-4"
        >
          {{ $options.SCOPE_LABELS.READ }}
          <gl-icon
            v-gl-tooltip
            name="information-o"
            :title="$options.i18n.readDetailsTooltip"
            :aria-label="$options.i18n.readDetailsTooltip"
            data-testid="read-details-tooltip-icon"
            tabindex="0"
            class="gl-ml-1"
            @click.prevent
          />
          <p class="gl-text-subtle">
            {{
              s__(
                'SecretsManagerPermissions|Read secret metadata. Does not grant permission to read secret values.',
              )
            }}
          </p>
        </gl-form-checkbox>
        <gl-form-checkbox
          v-model="actions.read_value"
          data-testid="read-value-checkbox"
          class="-gl-mb-4"
          :disabled="!actions.read"
        >
          {{ $options.SCOPE_LABELS.READ_VALUE }}
          <p class="gl-text-subtle">
            {{ s__('SecretsManagerPermissions|Retrieve secret values through the API.') }}
          </p>
        </gl-form-checkbox>
        <gl-form-checkbox
          v-model="actions.create"
          data-testid="create-checkbox"
          class="-gl-mb-4"
          :disabled="!actions.read"
        >
          {{ $options.SCOPE_LABELS.CREATE }}
          <p class="gl-text-subtle">
            {{
              s__(
                'SecretsManagerPermissions|Add new secrets. Does not grant permission to update existing secrets.',
              )
            }}
          </p>
        </gl-form-checkbox>
        <gl-form-checkbox
          v-model="actions.update"
          data-testid="update-checkbox"
          class="-gl-mb-4"
          :disabled="!actions.read"
        >
          {{ $options.SCOPE_LABELS.UPDATE }}
          <p class="gl-text-subtle">
            {{
              s__(
                'SecretsManagerPermissions|Update existing secrets. When cleared, users cannot update any secrets, including secrets they have created.',
              )
            }}
          </p>
        </gl-form-checkbox>
        <gl-form-checkbox
          v-model="actions.delete"
          data-testid="delete-checkbox"
          class="-gl-mb-4"
          :disabled="!actions.read"
        >
          {{ $options.SCOPE_LABELS.DELETE }}
          <p class="gl-text-subtle">
            {{ s__('SecretsManagerPermissions|Permanently delete secrets.') }}
          </p>
        </gl-form-checkbox>
      </gl-form-group>
    </gl-form>
  </gl-modal>
</template>
