<script>
import { GlLoadingIcon } from '@gitlab/ui';
import { handleLocationHash } from '~/lib/utils/common_utils';
import SafeHtml from '~/vue_shared/directives/safe_html';
import { renderGFM } from '~/behaviors/markdown/render_gfm';

export default {
  name: 'CiResourceReadme',
  components: {
    GlLoadingIcon,
  },
  directives: { SafeHtml },
  props: {
    readmeHtml: {
      type: String,
      required: false,
      default: null,
    },
    isLoading: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  computed: {
    // The readme element only exists once loading ends, so render GFM then.
    displayedReadmeHtml() {
      return this.isLoading ? null : this.readmeHtml;
    },
  },
  watch: {
    displayedReadmeHtml: {
      immediate: true,
      handler(newVal) {
        if (newVal) {
          this.$nextTick(() => {
            renderGFM(this.$refs.readme);
            handleLocationHash();
          });
        }
      },
    },
  },
};
</script>
<template>
  <div>
    <gl-loading-icon v-if="isLoading" class="gl-mt-5" size="lg" />
    <div v-else ref="readme" v-safe-html="readmeHtml" class="md"></div>
  </div>
</template>
