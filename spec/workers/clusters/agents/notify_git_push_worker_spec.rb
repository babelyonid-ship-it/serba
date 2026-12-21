# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Clusters::Agents::NotifyGitPushWorker, feature_category: :deployment_management do
  let_it_be(:project) { create(:project) }

  describe '#perform' do
    let(:project_id) { project.id }
    let(:kas_client) { instance_double(Gitlab::Kas::Client) }

    subject(:perform_worker) { described_class.new.perform(project_id) }

    it 'sends a git push event to KAS' do
      expect(Gitlab::Kas::Client).to receive(:new).and_return(kas_client)
      expect(kas_client).to receive(:send_git_push_event).with(project: project)

      perform_worker
    end

    context 'when the project no longer exists' do
      let(:project_id) { non_existing_record_id }

      it 'completes without raising an error or sending a git push event' do
        expect(Gitlab::Kas::Client).not_to receive(:new)

        expect { perform_worker }.not_to raise_error
      end
    end
  end
end
