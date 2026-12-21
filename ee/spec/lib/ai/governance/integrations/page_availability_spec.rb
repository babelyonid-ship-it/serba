# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Governance::Integrations::PageAvailability, feature_category: :ai_governance do
  let_it_be(:group) { create(:group) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:owner) { create(:user, owner_of: group) }
  let_it_be(:maintainer) { create(:user, maintainer_of: group) }

  let(:container) { group }
  let(:user) { owner }

  subject(:availability) { described_class.new(container, user) }

  before do
    stub_licensed_features(group_level_compliance_dashboard: true)
  end

  describe '#claude?' do
    it 'is true for an Owner of a top-level group' do
      expect(availability.claude?).to be(true)
    end

    context 'when the user is not an Owner' do
      let(:user) { maintainer }

      it { expect(availability.claude?).to be(false) }
    end

    context 'when the user is an auditor' do
      let(:user) { create(:user, :auditor) }

      it { expect(availability.claude?).to be(false) }
    end

    context 'when the group is a subgroup' do
      let(:container) { subgroup }

      it { expect(availability.claude?).to be(false) }
    end

    context 'when the ai_claude_integration_ui feature flag is disabled' do
      before do
        stub_feature_flags(ai_claude_integration_ui: false)
      end

      it { expect(availability.claude?).to be(false) }
    end

    context 'when the feature flag is enabled for another group' do
      before do
        stub_feature_flags(ai_claude_integration_ui: create(:group))
      end

      it { expect(availability.claude?).to be(false) }
    end

    context 'when the ai_connector_management feature flag is disabled' do
      before do
        stub_feature_flags(ai_connector_management: false)
      end

      it { expect(availability.claude?).to be(false) }
    end
  end

  describe '#compliance_api?' do
    it 'is true for a user who can read the Compliance API integration' do
      expect(availability.compliance_api?).to be(true)
    end

    context 'when the user cannot read the Compliance API integration' do
      let(:user) { maintainer }

      it { expect(availability.compliance_api?).to be(false) }
    end

    context 'when the claude_code_compliance_api_ingestion feature flag is disabled' do
      before do
        stub_feature_flags(claude_code_compliance_api_ingestion: false)
      end

      it { expect(availability.compliance_api?).to be(false) }
    end

    context 'when the group is not licensed for the compliance dashboard' do
      before do
        stub_licensed_features(group_level_compliance_dashboard: false)
      end

      it 'is false, and Claude stays available', :aggregate_failures do
        expect(availability.compliance_api?).to be(false)
        expect(availability.claude?).to be(true)
      end
    end
  end

  describe '#available?' do
    using RSpec::Parameterized::TableSyntax

    where(:compliance_api_flag, :claude_flag, :expected) do
      true  | true  | true
      true  | false | true
      false | true  | true
      false | false | false
    end

    with_them do
      before do
        stub_feature_flags(
          claude_code_compliance_api_ingestion: compliance_api_flag,
          ai_claude_integration_ui: claude_flag
        )
      end

      it { expect(availability.available?).to be(expected) }
    end

    context 'when the user is not an Owner' do
      let(:user) { maintainer }

      it { expect(availability.available?).to be(false) }
    end
  end
end
