# frozen_string_literal: true

# The bl_security flow (and with it agentic analyzer ingestion) needs the instance beta setting on
# Self-Managed, the default deployment in specs.
RSpec.shared_context 'with bl_security enabled for the instance' do
  before do
    stub_application_setting(instance_level_ai_beta_features_enabled: true)
  end
end
