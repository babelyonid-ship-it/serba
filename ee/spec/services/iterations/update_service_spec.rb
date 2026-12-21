# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Iterations::UpdateService, feature_category: :team_planning do
  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, maintainers: user) }
  let_it_be(:iteration, freeze: false) do
    create(:iteration, iterations_cadence: create(:iterations_cadence, group: group))
  end

  describe '#execute' do
    context 'with valid params' do
      subject(:result) { described_class.new(group, user, { title: 'new_title' }).execute(iteration) }

      it { expect(result).to be_success }
      it { expect(result.payload[:iteration].title).to eq('new_title') }

      it 'ignores state change attempts' do
        expect do
          described_class.new(group, user, { state_enum: 'activate' }).execute(iteration)
        end.not_to change { iteration.state_enum }
      end
    end

    shared_examples 'an operation that is not allowed' do
      it 'returns a forbidden error and leaves the iteration unchanged', :aggregate_failures do
        response = described_class.new(group, current_user, { title: 'new_title' }).execute(iteration)

        expect(response).to be_error
        expect(response.message).to eq('Operation not allowed')
        expect(response.http_status).to eq(403)
        expect(iteration.reload.title).not_to eq('new_title')
      end
    end

    context 'when the user cannot update iterations' do
      let_it_be(:current_user) { create(:user, guest_of: group) }

      before do
        stub_licensed_features(iterations: true)
      end

      it_behaves_like 'an operation that is not allowed'
    end

    context 'when iterations are not licensed' do
      let(:current_user) { user }

      before do
        stub_licensed_features(iterations: false)
      end

      it_behaves_like 'an operation that is not allowed'
    end
  end
end
