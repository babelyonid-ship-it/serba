# frozen_string_literal: true

require 'spec_helper'

RSpec.describe FeatureFlagEntity do
  let(:feature_flag) { build_stubbed(:operations_feature_flag, project: project, iid: 1) }
  let(:project) { create(:project, developers: user) }
  let(:request) { double('request', current_user: user) }
  let(:user) { create(:user) }
  let(:entity) { described_class.new(feature_flag, request: request) }

  subject { entity.as_json }

  it 'has feature flag attributes' do
    expect(subject).to include(:id, :active, :created_at, :updated_at,
      :description, :name, :edit_path, :destroy_path)
  end

  context 'when the user is a reporter' do
    let(:project) { create(:project, reporters: user) }

    it 'does not expose the edit, update or destroy paths' do
      expect(subject).not_to include(:edit_path, :update_path, :destroy_path)
    end
  end
end
