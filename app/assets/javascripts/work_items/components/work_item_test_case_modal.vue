<script>
import { GlEmptyState, GlModal, GlSprintf } from '@gitlab/ui';

export default {
  name: 'WorkItemTestCaseModal',
  components: {
    GlEmptyState,
    GlModal,
    GlSprintf,
  },
  emits: ['hide'],
};
</script>

<template>
  <gl-modal
    modal-id="work-item-test-case-modal"
    hide-footer
    size="sm"
    visible
    :aria-label="s__('WorkItem|A new experience for test cases')"
    @hide="$emit('hide')"
  >
    <gl-empty-state
      class="gl-mt-0"
      illustration-name="empty-issues-md"
      :title="s__('WorkItem|A new experience for test cases')"
    >
      <template #description>
        <gl-sprintf
          :message="
            s__(
              'WorkItem|Test cases are now work items, complete with %{boldStart}status%{boldEnd}, %{boldStart}custom fields%{boldEnd}, and an %{boldStart}enhanced UI%{boldEnd}.',
            )
          "
        >
          <template #bold="{ content }">
            <span class="gl-font-bold">{{ content }}</span>
          </template>
        </gl-sprintf>
      </template>
    </gl-empty-state>
  </gl-modal>
</template>
