# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Security::SecurityPostureCountersType, feature_category: :security_asset_inventories do
  include GraphqlHelpers

  let(:expected_fields) { %i[total with_scanners with_failures with_stale with_triage_coverage] }

  subject { described_class }

  it { is_expected.to have_graphql_fields(expected_fields) }

  describe '#with_triage_coverage' do
    let_it_be(:group) { create(:group) }
    let_it_be(:developer) { create(:user, developer_of: group) }
    let_it_be(:non_member) { create(:user) }

    let(:counters) { described_class::GroupCounters.new(group: group, with_triage_coverage: 2) }

    before do
      stub_licensed_features(security_inventory: true, security_scan_profiles: true)
    end

    it 'returns the count when the user can read the security scan profiles of the group' do
      expect(resolve_field(:with_triage_coverage, counters, current_user: developer)).to eq(2)
    end

    it 'returns nil when the user cannot read the security scan profiles of the group' do
      expect(resolve_field(:with_triage_coverage, counters, current_user: non_member)).to be_nil
    end
  end
end
