<script>
import { GlDisclosureDropdown, GlDisclosureDropdownItem } from '@gitlab/ui';
import { s__ } from '~/locale';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import {
  NAMESPACE_PERMISSION_READ_REPOSITORY,
  NAMESPACE_PERMISSION_READ_ROLE_ASSIGNMENT,
  REPOSITORY_FORMAT_SIGNING_KEYS,
} from '../../constants';
import { availableRepositoryFormats } from '../../formats';
import { permissionAllows } from '../../graphql/utils/permissions';

export default {
  name: 'ArtifactRegistryRepositoriesActionsMenu',
  components: {
    GlDisclosureDropdown,
    GlDisclosureDropdownItem,
  },
  mixins: [glFeatureFlagsMixin()],
  inject: {
    organizationAccessPath: { default: null },
  },
  props: {
    permissions: {
      type: Object,
      required: false,
      default: null,
    },
    placement: {
      type: String,
      required: false,
      default: 'bottom-end',
    },
  },
  emits: ['open-signing-keys'],
  computed: {
    canManageAccess() {
      return (
        Boolean(this.organizationAccessPath) &&
        permissionAllows(this.permissions, NAMESPACE_PERMISSION_READ_ROLE_ASSIGNMENT)
      );
    },
    manageAccessItem() {
      return {
        text: s__('ArtifactRegistry|Manage access'),
        href: this.organizationAccessPath,
      };
    },
    canSeeSigningKeys() {
      const signsKeys = availableRepositoryFormats({ glFeatures: this.glFeatures }).some(
        (format) => REPOSITORY_FORMAT_SIGNING_KEYS[format],
      );

      return signsKeys && permissionAllows(this.permissions, NAMESPACE_PERMISSION_READ_REPOSITORY);
    },
    signingKeysItem() {
      return {
        text: s__('ArtifactRegistry|Signing keys'),
        action: () => {
          this.$refs.dropdown.closeAndFocus();
          this.$emit('open-signing-keys');
        },
      };
    },
  },
  methods: {
    // eslint-disable-next-line vue/no-unused-properties -- called from parent component via $refs
    focusToggle() {
      this.$refs.dropdown?.focusToggle();
    },
  },
};
</script>

<template>
  <gl-disclosure-dropdown
    v-if="canManageAccess || canSeeSigningKeys"
    ref="dropdown"
    icon="ellipsis_v"
    :toggle-text="__('More actions')"
    text-sr-only
    category="tertiary"
    no-caret
    :placement="placement"
    data-testid="more-actions"
  >
    <gl-disclosure-dropdown-item
      v-if="canManageAccess"
      :item="manageAccessItem"
      data-testid="manage-access"
    />
    <gl-disclosure-dropdown-item
      v-if="canSeeSigningKeys"
      :item="signingKeysItem"
      data-testid="signing-keys"
    />
  </gl-disclosure-dropdown>
</template>
