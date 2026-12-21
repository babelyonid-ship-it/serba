# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['PolicyApprovalGroup'], feature_category: :security_policy_management do
  include GraphqlHelpers

  let(:fields) { %i[id full_path web_path web_url avatar_url] }

  it { expect(described_class).to have_graphql_fields(fields) }

  describe 'web_path' do
    let(:group) { build_stubbed(:group) }

    it 'returns the relative group path' do
      expect(resolve_field(:web_path, group)).to eq("/groups/#{group.full_path}")
    end
  end
end
