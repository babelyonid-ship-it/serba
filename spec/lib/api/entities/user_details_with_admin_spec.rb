# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::Entities::UserDetailsWithAdmin, feature_category: :user_profile do
  let(:current_user) { create(:user, :admin) }

  subject(:entity) do
    described_class.new(create(:user, :with_namespace, timezone: 'America/Los_Angeles'), current_user: current_user)
  end

  it 'exposes local_time_iso8601' do
    travel_to Time.find_zone('America/Los_Angeles').local(2021, 7, 20, 15, 30, 45) do
      expect(entity.as_json[:local_time_iso8601]).to eq('2021-07-20T15:30:45')
    end
  end
end
