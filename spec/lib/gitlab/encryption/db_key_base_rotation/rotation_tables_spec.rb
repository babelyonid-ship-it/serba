# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Encryption::DbKeyBaseRotation::RotationTables, feature_category: :cell do
  describe '.in_order' do
    it 'is every table except p_ci_builds, and the tables with encrypted files' do
      registry_table_names = Gitlab::Encryption::DbKeyBaseRotation::Registry.tables.map(&:name) - %w[p_ci_builds]

      expect(described_class.in_order.map(&:name))
        .to match_array(registry_table_names + %w[terraform_state_versions ci_pipeline_artifacts])
    end

    it 'has the tables with encrypted files when given' do
      expect(described_class.in_order(%w[ci_pipeline_artifacts web_hooks]).map(&:name))
        .to eq(%w[web_hooks ci_pipeline_artifacts])
    end

    it 'only has the given tables' do
      expect(described_class.in_order(%w[web_hooks ci_variables]).map(&:name)).to eq(%w[ci_variables web_hooks])
    end

    it 'raises for a table without encrypted columns or files' do
      expect { described_class.in_order(%w[web_hooks unknown_table]) }
        .to raise_error(ArgumentError, 'No column or file encrypted with db_key_base in unknown_table')
    end

    it 'raises for p_ci_builds' do
      expect { described_class.in_order(%w[web_hooks p_ci_builds]) }
        .to raise_error(ArgumentError, 'p_ci_builds is not re-encrypted: its tokens age out')
    end

    it 'orders sensitive tables first, then tables with tokens, and huge tables last', :aggregate_failures do
      names = described_class.in_order.map(&:name)

      expect(names.first(described_class::FIRST_TABLES.size)).to eq(described_class::FIRST_TABLES)
      expect(names.last(described_class::LAST_TABLES.size)).to eq(described_class::LAST_TABLES)
      expect(names.index('deploy_tokens')).to be < names.index('chat_names')
      expect(names.index('chat_names')).to be < names.index('terraform_state_versions')
      expect(names.index('terraform_state_versions')).to be < names.index('ci_pipeline_artifacts')
    end
  end
end
