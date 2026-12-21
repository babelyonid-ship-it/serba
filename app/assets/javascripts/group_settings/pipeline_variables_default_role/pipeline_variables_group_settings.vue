<script>
import PipelineVariablesDefaultRole from './pipeline_variables_default_role.vue';
import PipelineVariablesMigration from './pipeline_variables_migration.vue';

export default {
  name: 'PipelineVariablesGroupSettings',
  components: {
    PipelineVariablesDefaultRole,
    PipelineVariablesMigration,
  },
};
</script>
<template>
  <div>
    <pipeline-variables-default-role />
    <pipeline-variables-migration />
  </div>
</template>
