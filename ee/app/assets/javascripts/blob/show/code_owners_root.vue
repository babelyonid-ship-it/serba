<script>
import CodeOwners from 'ee/vue_shared/components/code_owners/code_owners.vue';
import repositoryPathMixin from '~/repository/mixins/repository_path';

export default {
  name: 'BlobShowCodeOwnersRoot',
  components: {
    CodeOwners,
  },
  mixins: [repositoryPathMixin],
  props: {
    projectPath: {
      type: String,
      required: true,
    },
    branch: {
      type: String,
      required: false,
      default: '',
    },
    canViewBranchRules: {
      type: Boolean,
      required: false,
      default: false,
    },
    branchRulesPath: {
      type: String,
      required: false,
      default: '',
    },
  },
};
</script>

<template>
  <code-owners
    :project-path="projectPath"
    :file-path="computedPath"
    :branch="branch"
    :can-view-branch-rules="canViewBranchRules"
    :branch-rules-path="branchRulesPath"
  />
</template>
