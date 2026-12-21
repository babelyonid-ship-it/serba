<script>
import { GlAlert, GlButton, GlIcon, GlLink, GlSprintf } from '@gitlab/ui';
import { helpPagePath } from '~/helpers/help_page_helper';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';

export default {
  name: 'OfflineTransferApp',
  components: {
    GlAlert,
    GlButton,
    GlIcon,
    GlLink,
    GlSprintf,
  },
  mixins: [glFeatureFlagsMixin()],
  props: {
    exportPath: {
      type: String,
      required: true,
    },
    importPath: {
      type: String,
      required: true,
    },
  },
  computed: {
    exportsEnabled() {
      return this.glFeatures.offlineTransferExports;
    },
    importsEnabled() {
      return this.glFeatures.offlineTransferImports;
    },
  },
  offlineTransferPath: helpPagePath('user/import/gitlab_instances/offline-transfer-migrations.md'),
  directTransferPath: helpPagePath('user/group/import/direct_transfer_migrations.md'),
};
</script>

<template>
  <div class="gl-my-5 gl-flex gl-flex-col gl-gap-6">
    <header>
      <h1 class="gl-heading-display">{{ s__('OfflineTransfer|Offline transfer') }}</h1>
      <p class="gl-mb-0 gl-text-lg" data-testid="offline-transfer-subheading">
        {{
          s__(
            'OfflineTransfer|Migrate groups and projects between GitLab instances that have no network connection between them using cloud-based storage.',
          )
        }}
        <gl-link :href="$options.offlineTransferPath" target="_blank" show-external-icon>
          {{ __('Learn more') }}
        </gl-link>
      </p>
    </header>

    <gl-alert variant="info" :dismissible="false">
      <gl-sprintf
        :message="
          s__(
            'OfflineTransfer|Offline transfer requires a configured %{boldStart}AWS S3 object storage service%{boldEnd}. Set up your bucket and credentials before starting.',
          )
        "
      >
        <template #bold="{ content }">
          <strong>{{ content }}</strong>
        </template>
      </gl-sprintf>
    </gl-alert>

    <div class="gl-flex gl-flex-col gl-gap-6">
      <div
        v-if="exportsEnabled"
        class="gl-border gl-flex gl-flex-1 gl-flex-col gl-items-start gl-gap-3 gl-rounded-md gl-p-7 gl-pt-5"
      >
        <span class="gl-p-3">
          <gl-icon name="upload" />
        </span>
        <h2 class="gl-heading-3 gl-mb-0">{{ s__('OfflineTransfer|Export groups') }}</h2>
        <p class="gl-mb-3 gl-text-lg gl-text-subtle">
          {{
            s__('OfflineTransfer|Choose top-level groups to export to an object storage location.')
          }}
        </p>
        <gl-button
          variant="confirm"
          category="primary"
          :href="exportPath"
          data-testid="export-button"
        >
          {{ s__('OfflineTransfer|Start offline export') }}
        </gl-button>
      </div>

      <div
        v-if="importsEnabled"
        class="gl-border gl-flex gl-flex-1 gl-flex-col gl-items-start gl-gap-3 gl-rounded-md gl-p-7 gl-pt-5"
      >
        <span class="gl-p-3">
          <gl-icon name="download" />
        </span>
        <h2 class="gl-heading-3 gl-mb-0">{{ s__('OfflineTransfer|Import groups') }}</h2>
        <p class="gl-mb-3 gl-text-lg gl-text-subtle">
          {{
            s__('OfflineTransfer|Import groups from object storage that contains exported groups.')
          }}
        </p>
        <gl-button
          variant="confirm"
          category="primary"
          :href="importPath"
          data-testid="import-button"
        >
          {{ s__('OfflineTransfer|Start offline import') }}
        </gl-button>
      </div>
    </div>

    <gl-alert
      variant="tip"
      :title="s__('OfflineTransfer|Do you need offline transfer?')"
      :dismissible="false"
    >
      <gl-sprintf
        :message="
          s__(
            'OfflineTransfer|If your GitLab instances can access each other over a network, use direct transfer instead. %{linkStart}Direct transfer%{linkEnd} migrates groups and projects directly without separate export and import steps.',
          )
        "
      >
        <template #link="{ content }">
          <gl-link :href="$options.directTransferPath" target="_blank" show-external-icon>
            {{ content }}
          </gl-link>
        </template>
      </gl-sprintf>
    </gl-alert>
  </div>
</template>
