# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::MutationType, feature_category: :api do
  describe 'deprecated mutations' do
    using RSpec::Parameterized::TableSyntax

    where(:field_name, :reason, :milestone) do
      'ApiFuzzingCiConfigurationCreate' | 'The configuration snippet is now generated client-side' | '15.1'
    end

    with_them do
      let(:field) { get_field(field_name) }

      it { expect(field).not_to be_present }
    end
  end

  def get_field(name)
    described_class.fields[GraphqlHelpers.fieldnamerize(name)]
  end

  # Remove in 19.8 with the aliases: https://gitlab.com/gitlab-org/gitlab/-/work_items/641083
  describe 'Artifact Central rename aliases' do
    # Added after the rename, so no client from before it calls an old name.
    let(:post_rename_fields) do
      %w[artifactCentralDebianSigningKeySetDefault artifactCentralDebianSigningKeyDelete]
    end

    let(:new_fields) do
      described_class.fields.select do |name, _|
        name.start_with?('artifactCentral') && post_rename_fields.exclude?(name)
      end
    end

    it 'keeps every new mutation mounted under its old name', :aggregate_failures do
      new_fields.each do |new_name, new_field|
        old_name = new_name.sub('artifactCentral', 'artifactRegistry')
        old_field = described_class.fields[old_name]

        expect(old_field).to be_present, "#{new_name} has no alias #{old_name}"
        expect(old_field.mutation.superclass).to eq(new_field.mutation) if old_field
      end
    end
  end

  describe '.authorization' do
    it 'allows ai_features and ai_workflows scope token' do
      expect(described_class.authorization.permitted_scopes).to include(:ai_features, :ai_workflows)
    end
  end

  describe 'ASCP mutation scopes' do
    using RSpec::Parameterized::TableSyntax

    where(:field_name) do
      [
        ['ascpScanCreate'],
        ['ascpComponentCreate'],
        ['ascpSecurityContextCreate']
      ]
    end

    with_them do
      it 'includes api and ai_workflows scopes' do
        mutation = described_class.fields[field_name]
        expect(mutation.instance_variable_get(:@scopes)).to match_array([:api, :ai_workflows])
      end
    end
  end

  describe 'vulnerability mutation scopes' do
    using RSpec::Parameterized::TableSyntax

    where(:field_name) do
      [
        ['vulnerabilityRevertToDetected'],
        ['vulnerabilityDismiss'],
        ['vulnerabilityConfirm'],
        ['vulnerabilitiesSeverityOverride'],
        ['vulnerabilityIssueLinkCreate'],
        ['vulnerabilitiesCreateIssue'],
        ['startVulnerabilityWorkflow'],
        ['cancelVulnerabilityWorkflow']
      ]
    end

    with_them do
      it 'includes api and ai_workflows scopes' do
        mutation = described_class.fields[field_name]
        expect(mutation.instance_variable_get(:@scopes)).to match_array([:api, :ai_workflows])
      end
    end
  end
end
