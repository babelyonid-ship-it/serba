<script>
import { GlBadge, GlCard, GlFormCheckbox, GlIcon } from '@gitlab/ui';

export default {
  name: 'UpdateJobsWithDuoCard',
  components: {
    GlBadge,
    GlCard,
    GlFormCheckbox,
    GlIcon,
  },
  props: {
    checked: {
      type: Boolean,
      required: true,
    },
  },
  emits: ['change'],
};
</script>

<template>
  <gl-card class="gl-mt-5" data-testid="update-jobs-with-duo">
    <div class="gl-flex gl-flex-col gl-gap-4">
      <div class="gl-flex gl-flex-wrap gl-items-center gl-gap-3">
        <gl-icon name="tanuki-ai" />
        <h2 class="gl-heading-4 gl-mb-0">
          {{ s__('SecretsManagerMigration|Update job references with GitLab Duo') }}
        </h2>
        <gl-badge>{{ s__('SecretsManagerMigration|Optional') }}</gl-badge>
      </div>
      <p class="gl-mb-0">
        {{ s__('SecretsManagerMigration|Here is what happens after the secrets are created:') }}
      </p>
      <ul class="gl-m-0 gl-pl-5">
        <li>
          {{
            s__(
              'SecretsManagerMigration|GitLab Duo adds the matching secret to the jobs listed under Pipeline impact.',
            )
          }}
        </li>
        <li>
          {{
            s__(
              'SecretsManagerMigration|GitLab Duo opens a draft merge request, so nothing changes until you merge it.',
            )
          }}
        </li>
        <li>
          {{
            s__(
              'SecretsManagerMigration|Your variables stay in place, so nothing breaks while you review.',
            )
          }}
        </li>
        <li>
          {{
            s__(
              'SecretsManagerMigration|Some jobs might need a manual change, such as a job that reads a variable from a script file. Check the draft merge request.',
            )
          }}
        </li>
      </ul>
      <gl-form-checkbox :checked="checked" @change="$emit('change', $event)">
        {{ s__('SecretsManagerMigration|Prepare a draft merge request with GitLab Duo') }}
      </gl-form-checkbox>
    </div>
  </gl-card>
</template>
