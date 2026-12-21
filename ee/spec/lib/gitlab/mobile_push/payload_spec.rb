# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::MobilePush::Payload, feature_category: :mobile do
  include MobilePushHelpers

  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user, developer_of: project) }

  describe 'a to-do for an agent session that waits for input' do
    let_it_be(:workflow) { create(:duo_workflows_workflow, project: project, user: user, title: 'Fix the pipeline') }
    let_it_be(:todo) do
      create(:todo, :duo_workflow_input_required, user: user, author: user, project: project, target: workflow)
    end

    let(:thread_id) { "#{project.full_path}/Ai::DuoWorkflows::Workflow/#{workflow.id}" }

    subject(:payload) { described_class.new(todo, mode: :full) }

    it 'titles the alert with the session and names the project, without a reference', :aggregate_failures do
      expect(payload.title).to eq('Fix the pipeline')
      expect(payload.subtitle).to eq(project.full_path)
    end

    it 'words the body after the Web to-do row, without the author' do
      expect(payload.body).to eq('Approval needed to proceed with next step.')
    end

    it 'threads the alerts of one session together' do
      expect(payload.thread_id).to eq(thread_id)
    end

    it 'routes by the session URL, as a session has no iid' do
      expect(payload.gitlab_data).to include(
        action: 'duo_workflow_input_required',
        target_type: 'Ai::DuoWorkflows::Workflow',
        project_path: project.full_path,
        iid: nil,
        target_url: workflow.web_url
      )
    end

    context 'in encrypted mode' do
      let(:key) { SecureRandom.random_bytes(32) }
      let(:subscription) do
        build(:mobile_device_push_subscription, user: user, content_key: Base64.strict_encode64(key))
      end

      it 'seals the same content', :aggregate_failures do
        envelope = described_class.new(todo, mode: :encrypted).gitlab_data_for(subscription)[:content]
        plaintext = open_envelope(envelope, key: key, device_token: subscription.device_token)

        expect(plaintext).to include(
          'title' => 'Fix the pipeline',
          'subtitle' => project.full_path,
          'body' => 'Approval needed to proceed with next step.',
          'thread_id' => thread_id
        )
        expect(plaintext['gitlab']).to include('iid' => nil, 'target_url' => workflow.web_url)
      end
    end
  end
end
