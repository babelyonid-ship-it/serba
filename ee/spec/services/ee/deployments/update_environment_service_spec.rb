# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Deployments::UpdateEnvironmentService, feature_category: :continuous_delivery do
  include ::EE::GeoHelpers

  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:deployment, freeze: false) { create(:deployment, :success, project: project) }

  subject(:update_service) { described_class.new(deployment) }

  describe '#execute' do
    context 'when the GitLab instance is a primary Geo site' do
      it 'calls replicator to update Geo' do
        stub_primary_node

        expect(project).to receive(:geo_handle_after_update).once

        update_service.execute
      end
    end

    context 'when the GitLab instance is not a primary Geo site' do
      it 'does not call replicator to update Geo' do
        expect(project).not_to receive(:geo_handle_after_update)

        update_service.execute
      end
    end

    it 'returns the deployment' do
      expect(update_service.execute).to eq(deployment)
    end
  end
end
