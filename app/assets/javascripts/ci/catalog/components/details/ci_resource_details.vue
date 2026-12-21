<script>
import { GlTab, GlTabs } from '@gitlab/ui';
import { s__ } from '~/locale';
import CiResourceComponents from './ci_resource_components.vue';
import CiResourceReadme from './ci_resource_readme.vue';

export default {
  name: 'CiResourceDetails',
  components: {
    CiResourceReadme,
    CiResourceComponents,
    GlTab,
    GlTabs,
  },
  componentStyles: ['gl-mt-3'],
  props: {
    // eslint-disable-next-line vue/no-unused-properties -- The page passes it in both editions; only the EE wrapper reads it
    resourcePath: {
      type: String,
      required: false,
      default: null,
    },
    components: {
      type: Array,
      required: false,
      default: () => [],
    },
    isLoadingComponents: {
      type: Boolean,
      required: false,
      default: false,
    },
    readmeHtml: {
      type: String,
      required: false,
      default: null,
    },
    isLoadingReadme: {
      type: Boolean,
      required: false,
      default: false,
    },
    showUsageCount: {
      type: Boolean,
      required: false,
      default: true,
    },
  },
  i18n: {
    tabs: {
      components: s__('CiCatalog|Components'),
      readme: s__('CiCatalog|Readme'),
    },
  },
};
</script>

<template>
  <gl-tabs sync-active-tab-with-query-params>
    <gl-tab :title="$options.i18n.tabs.components" query-param-value="components" lazy>
      <ci-resource-components
        :class="$options.componentStyles"
        :components="components"
        :is-loading="isLoadingComponents"
        :show-usage-count="showUsageCount"
      />
    </gl-tab>
    <gl-tab :title="$options.i18n.tabs.readme" query-param-value="readme" lazy>
      <ci-resource-readme
        :class="$options.componentStyles"
        :readme-html="readmeHtml"
        :is-loading="isLoadingReadme"
      />
    </gl-tab>
    <slot name="extra-tabs" />
  </gl-tabs>
</template>
