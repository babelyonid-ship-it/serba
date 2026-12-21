// Each key is a category of console message the integration lane tolerates.
// A category that keeps growing signals a missing capability in our test setup.
export const CONSOLE_IGNORES = {
  'apollo-cache-data-may-be-lost': {
    pattern: /^Cache data may be lost when replacing the \w+ field/,
    reason:
      'The Query field has no merge function, so Apollo warns when a second query replaces it.',
    files: [
      'ee/spec/frontend/integration/ai_duo_panel/duo_agentic_chat/additional_context_spec.js',
      'ee/spec/frontend/integration/ai_duo_panel/duo_agentic_chat/stream_adoption_spec.js',
      'ee/spec/frontend/integration/ci/admin_jobs/admin_jobs_spec.js',
    ],
  },
  'mr-widget-root-pinia': {
    pattern: /Property "\$pinia" was accessed during render/,
    reason:
      'The MR widget root has no `pinia` option on the page either. Its stores still work through the active Pinia.',
    files: [
      'ee/spec/frontend/integration/merge_request_widget/merge_states_spec.js',
      'ee/spec/frontend/integration/merge_request_widget/pipelines_spec.js',
      'ee/spec/frontend/integration/merge_request_widget/reports_spec.js',
      'ee/spec/frontend/integration/merge_request_widget/store_contract_spec.js',
    ],
  },
};
