# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ArtifactRegistry::RpmSettingsPresenter, feature_category: :artifact_registry do
  let(:organization) { build_stubbed(:organization) }
  let(:settings) do
    {
      'signing_key_id' => 'key-a', 'signing_key_fingerprint' => 'A' * 40,
      'secondary_signing_key_id' => 'key-b', 'secondary_signing_key_fingerprint' => 'B' * 40
    }
  end

  subject(:presenter) { described_class.new(settings, organization: organization) }

  it 'reads the key ids and fingerprints from the settings', :aggregate_failures do
    expect(presenter.signing_key_id).to eq('key-a')
    expect(presenter.signing_key_fingerprint).to eq('A' * 40)
    expect(presenter.secondary_signing_key_id).to eq('key-b')
    expect(presenter.secondary_signing_key_fingerprint).to eq('B' * 40)
    expect(presenter.organization).to eq(organization)
  end

  describe '#declarative_policy_subject' do
    it 'authorizes against the organization, which has a policy' do
      expect(DeclarativePolicy.class_for(presenter.declarative_policy_subject))
        .to eq(::Organizations::OrganizationPolicy)
    end
  end
end
