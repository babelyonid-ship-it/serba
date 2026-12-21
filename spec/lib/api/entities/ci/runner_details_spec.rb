# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::Entities::Ci::RunnerDetails, feature_category: :runner_core do
  let_it_be(:runner) { create(:ci_runner, token_expires_at: 1.day.from_now) }

  subject(:runner_details) { described_class.new(runner, current_user: user).as_json }

  context 'when the user can read sensitive runner data', :enable_admin_mode do
    let_it_be(:user) { create(:admin) }

    it 'exposes the token expiry' do
      expect(runner_details[:token_expires_at]).to eq(runner.token_expires_at)
    end
  end

  context 'when the user cannot read sensitive runner data' do
    let_it_be(:user) { create(:user) }

    it 'does not expose the token expiry' do
      expect(runner_details).not_to have_key(:token_expires_at)
    end
  end
end
