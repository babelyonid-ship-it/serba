# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Ai::Catalog::Flows::SyncSettings, feature_category: :ai_abstraction_layer do
  describe '.sync_needed?' do
    using RSpec::Parameterized::TableSyntax

    where(:setting_names, :flow_refs, :sync_needed) do
      %w[duo_features_enabled]                | nil                 | true
      %w[lock_duo_features_enabled]           | nil                 | true
      %w[duo_remote_flows_enabled]            | nil                 | true
      %w[lock_duo_remote_flows_enabled]       | nil                 | true
      %w[duo_foundational_flows_enabled]      | nil                 | true
      %w[lock_duo_foundational_flows_enabled] | nil                 | true
      %i[lock_duo_remote_flows_enabled]       | nil                 | true
      %w[duo_auto_mode_enabled]               | nil                 | false
      []                                      | nil                 | false
      []                                      | []                  | true
      %w[duo_auto_mode_enabled]               | %w[fix_pipeline/v1] | true
    end

    with_them do
      it 'is true only for a setting or lock that decides which projects may have flows, or a flow selection' do
        expect(described_class.sync_needed?(setting_names, flow_refs)).to be(sync_needed)
      end
    end
  end
end
