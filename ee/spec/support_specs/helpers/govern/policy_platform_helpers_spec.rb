# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyPlatformHelpers, feature_category: :security_policy_management do
  include described_class

  let(:organization) { build_stubbed(:organization) }
  let(:user) { build_stubbed(:user) }
  let(:attributes) { { display_name: 'Nightly freeze', trigger_key: 'project.before_settings_update' } }

  describe '#stub_policy_platform_client_for' do
    let!(:pinned) { stub_policy_platform_client_for(organization) }

    it 'keeps the user of each caller apart', :aggregate_failures do
      reader = Govern::PolicyPlatform.client(organization)
      writer = Govern::PolicyPlatform.client(organization, user: user)

      expect { reader.create_policy(attributes) }.to raise_error(ArgumentError, /needs a user/)
      expect(writer.create_policy(attributes).display_name).to eq('Nightly freeze')
    end

    it 'applies stubs on the pinned fake to every caller' do
      allow(pinned).to receive(:list_policies).and_raise(Govern::PolicyPlatform::Unavailable)

      expect { Govern::PolicyPlatform.client(organization).list_policies }
        .to raise_error(Govern::PolicyPlatform::Unavailable)
    end
  end
end
