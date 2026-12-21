# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Governance::McpRegistryAvailability, feature_category: :ai_abstraction_layer do
  let_it_be(:user) { build_stubbed(:user) }

  let(:flag_enabled) { true }
  let(:saas) { false }
  let(:dedicated) { false }
  let(:catalog_available_for_user) { true }
  let(:beta_features_accessible) { true }

  subject(:availability) { described_class.new(user) }

  before do
    stub_feature_flags(ai_catalog_mcp_servers: flag_enabled)
    stub_saas_features(ai_catalog: saas)
    stub_application_setting(gitlab_dedicated_instance: dedicated)
    allow(::Ai::Catalog).to receive(:available_for_user?).with(user).and_return(catalog_available_for_user)
    allow(::Ai::Catalog).to receive(:user_can_access_experimental_and_beta_features?)
      .with(user).and_return(beta_features_accessible)
  end

  describe '#unavailable_reason' do
    subject(:unavailable_reason) { availability.unavailable_reason }

    shared_examples 'a reason consistent with the policies' do |reason|
      it "returns #{reason.inspect} and matches mcp_servers_available?", :aggregate_failures do
        expect(unavailable_reason).to eq(reason)
        expect(::Ai::Catalog.mcp_servers_available?(user)).to eq(reason.nil?)
      end
    end

    context 'when everything is available' do
      it_behaves_like 'a reason consistent with the policies', nil

      context 'on GitLab.com' do
        let(:saas) { true }

        it_behaves_like 'a reason consistent with the policies', nil
      end
    end

    context 'when the feature flag is disabled' do
      let(:flag_enabled) { false }

      context 'on Self-Managed' do
        it_behaves_like 'a reason consistent with the policies', described_class::FLAG_DISABLED
      end

      context 'on GitLab.com' do
        let(:saas) { true }

        it_behaves_like 'a reason consistent with the policies', described_class::NOT_RELEASED
      end

      context 'on Dedicated' do
        let(:dedicated) { true }

        it_behaves_like 'a reason consistent with the policies', described_class::NOT_RELEASED
      end

      context 'when other checks also fail' do
        let(:catalog_available_for_user) { false }
        let(:beta_features_accessible) { false }

        it_behaves_like 'a reason consistent with the policies', described_class::FLAG_DISABLED
      end
    end

    context 'when Duo is unavailable for the user' do
      let(:catalog_available_for_user) { false }

      [false, true].each do |saas_value|
        context "with saas: #{saas_value}" do
          let(:saas) { saas_value }

          it_behaves_like 'a reason consistent with the policies', described_class::DUO_UNAVAILABLE
        end
      end

      context 'when experiments are also disabled' do
        let(:beta_features_accessible) { false }

        it_behaves_like 'a reason consistent with the policies', described_class::DUO_UNAVAILABLE
      end
    end

    context 'when experiment and beta features are disabled' do
      let(:beta_features_accessible) { false }

      context 'on GitLab.com' do
        let(:saas) { true }

        it_behaves_like 'a reason consistent with the policies', described_class::EXPERIMENTS_DISABLED_GROUP
      end

      context 'on Self-Managed' do
        it_behaves_like 'a reason consistent with the policies', described_class::EXPERIMENTS_DISABLED_INSTANCE
      end

      context 'on Dedicated' do
        let(:dedicated) { true }

        it_behaves_like 'a reason consistent with the policies', described_class::EXPERIMENTS_DISABLED_INSTANCE
      end
    end

    context 'when unavailable for a reason the sub-checks do not explain' do
      before do
        allow(::Ai::Catalog).to receive(:mcp_servers_available?).with(user).and_return(false)
      end

      it { is_expected.to eq(described_class::NOT_RELEASED) }
    end

    it 'memoizes the result' do
      expect(::Ai::Catalog).to receive(:mcp_servers_available?).once.and_return(true)

      2.times { availability.unavailable_reason }
    end
  end
end
