<script>
import { GlKeysetPagination } from '@gitlab/ui';

export default {
  name: 'RunnerPagination',
  components: {
    GlKeysetPagination,
  },
  props: {
    pageInfo: {
      required: false,
      type: Object,
      default: () => ({}),
    },
  },
  emits: ['input'],
  computed: {
    isShown() {
      const { hasPreviousPage, hasNextPage } = this.pageInfo;
      return hasPreviousPage || hasNextPage;
    },
  },
  methods: {
    prevPage() {
      this.$emit('input', {
        before: this.pageInfo.startCursor,
      });
    },
    nextPage() {
      this.$emit('input', {
        after: this.pageInfo.endCursor,
      });
    },
  },
};
</script>

<template>
  <gl-keyset-pagination
    v-if="isShown"
    class="gl-text-center"
    v-bind="pageInfo"
    @prev="prevPage"
    @next="nextPage"
  />
</template>
