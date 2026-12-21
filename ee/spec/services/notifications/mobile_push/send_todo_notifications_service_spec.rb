# frozen_string_literal: true

require 'spec_helper'
require 'apnotic'

RSpec.describe Notifications::MobilePush::SendTodoNotificationsService, feature_category: :mobile do
  include MobilePushHelpers

  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user, developer_of: project) }
  let_it_be(:workflow) do
    create(:duo_workflows_workflow, project: project, user: user, environment: :web, title: 'Fix the pipeline')
  end

  let_it_be(:todo) do
    create(:todo, :duo_workflow_input_required, user: user, author: user, project: project, target: workflow)
  end

  let(:key) { SecureRandom.random_bytes(32) }
  let(:connection) { instance_double(Apnotic::Connection, close: nil) }
  let(:sent) { [] }

  before do
    stub_config(
      mobile_push: { apns: { auth_key_path: '/tmp/key.p8', key_id: 'K', team_id: 'T', topic: 'com.gitlab.test' } }
    )
    allow(Apnotic::Connection).to receive_messages(new: connection, development: connection)
    allow(connection).to receive(:push) do |notification|
      sent << notification
      instance_double(Apnotic::Response, ok?: true)
    end

    allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(project, :duo_workflow).and_return(true)
    allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
      allow(authorizer).to receive(:allowed_to_use?).and_return(true)
    end
  end

  it 'pushes a session that waits for approval to its owner', :aggregate_failures do
    subscription = create(:mobile_device_push_subscription, user: user, content_key: Base64.strict_encode64(key))

    response = described_class.new([todo.id]).execute

    expect(response.payload[:results]).to eq('delivered' => 1)
    envelope = sent.sole.custom_payload[:gitlab][:content]
    expect(open_envelope(envelope, key: key, device_token: subscription.device_token)).to include(
      'title' => 'Fix the pipeline',
      'subtitle' => project.full_path,
      'body' => 'Approval needed to proceed with next step.'
    )
  end
end
