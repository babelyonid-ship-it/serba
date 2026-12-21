<script>
import { GlBreadcrumb } from '@gitlab/ui';

// Copy of `~/vue_shared/spa/components/spa_breadcrumbs.vue`, which links by `route.parent`, a
// field Vue Router 4 records lack. Switch back to it once
// https://gitlab.com/gitlab-org/gitlab/-/work_items/643768 is fixed.
export default {
  name: 'GitlabIntelligenceBreadcrumbs',
  components: {
    GlBreadcrumb,
  },
  props: {
    allStaticBreadcrumbs: {
      type: Array,
      required: true,
    },
  },
  computed: {
    crumbs() {
      const { params } = this.$route;
      const routeCrumbs = this.$route.matched
        .map((route) => ({
          text: this.crumbText(route),
          to: route.name ? { name: route.name, params } : { path: route.path },
        }))
        .filter((crumb) => crumb.text);

      return [...this.allStaticBreadcrumbs, ...routeCrumbs];
    },
  },
  methods: {
    // A route whose breadcrumb is only known once its page has loaded gives a function. It must
    // read state the page writes to an `observable()` from `~/lib/utils/observable`: the page is
    // a separate app, so `crumbs` updates only when reactive state the function reads changes.
    crumbText({ meta }) {
      return typeof meta?.text === 'function' ? meta.text() : meta?.text;
    },
  },
};
</script>

<template>
  <gl-breadcrumb :items="crumbs" :auto-resize="false" />
</template>
