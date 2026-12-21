# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::ToggleStarService, feature_category: :groups_and_projects do
  describe '#execute' do
    it 'toggles stars', :aggregate_failures do
      user = create :user
      stars = Projects::Stars.new(user)
      project = create(:project, :public)
      service = described_class.new(project: project, current_user: user)

      expect { service.execute }
        .to change { stars.starred?(project) }.from(false).to(true)
        .and not_change { project.reload.updated_at }

      expect { service.execute }
        .to change { stars.starred?(project) }.from(true).to(false)
        .and not_change { project.reload.updated_at }
    end

    it 'returns a success response' do
      response = described_class.new(project: create(:project, :public), current_user: create(:user)).execute

      expect(response).to be_success
    end

    shared_examples 'a forbidden toggle' do
      it 'returns an error and does not star the project', :aggregate_failures do
        response = nil

        expect { response = described_class.new(project: project, current_user: user).execute }
          .not_to change { UsersStarProject.count }

        expect(response).to be_error
        expect(response.reason).to eq(:forbidden)
        expect(response.message).to eq('You are not allowed to star or unstar this project.')
      end
    end

    context 'when the user cannot read the project' do
      let_it_be(:project) { create(:project, :private) }
      let_it_be(:user) { create(:user) }

      it_behaves_like 'a forbidden toggle'
    end

    context 'when there is no user' do
      let_it_be(:project) { create(:project, :public) }
      let(:user) { nil }

      it_behaves_like 'a forbidden toggle'
    end
  end
end
