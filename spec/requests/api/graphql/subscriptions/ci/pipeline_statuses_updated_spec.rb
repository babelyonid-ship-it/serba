# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Subscriptions::Ci::Pipelines::StatusesUpdated', feature_category: :continuous_integration do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be_with_reload(:project) { create(:project, maintainers: user) }
  let_it_be(:pipeline) { create(:ci_pipeline, project: project) }

  before do
    stub_const('GitlabSchema', Graphql::Subscriptions::ActionCable::MockGitlabSchema)
    Graphql::Subscriptions::ActionCable::MockActionCable.clear_mocks
  end

  def subscribe(arguments)
    channel = Graphql::Subscriptions::ActionCable::MockActionCable.get_mock_channel
    query = "subscription { ciPipelineStatusesUpdated(#{arguments}) { id } }"

    GitlabSchema.execute(query, context: { current_user: user, channel: channel })

    channel
  end

  def received_ids(channel)
    channel.mock_broadcasted_messages.map do |message|
      graphql_dig_at(graphql_data(message[:result]), :ciPipelineStatusesUpdated, :id)
    end
  end

  it 'reaches subscribers by project ID and by project path from the same triggers', :aggregate_failures do
    by_id = subscribe(%(projectId: "#{project.to_gid}"))
    by_path = subscribe(%(projectFullPath: "#{project.full_path}"))
    by_path_and_sha = subscribe(%(projectFullPath: "#{project.full_path}", sha: "#{pipeline.sha}"))

    GraphqlTriggers.ci_pipeline_statuses_updated(pipeline)

    expect(received_ids(by_id)).to eq([pipeline.to_gid.to_s])
    expect(received_ids(by_path)).to eq([pipeline.to_gid.to_s])
    expect(received_ids(by_path_and_sha)).to eq([pipeline.to_gid.to_s])
  end

  it 'reaches only the subscribers of the pipeline project #security', :aggregate_failures do
    other_project = create(:project, maintainers: user)
    by_path = subscribe(%(projectFullPath: "#{project.full_path}"))
    by_other_path = subscribe(%(projectFullPath: "#{other_project.full_path}"))

    GraphqlTriggers.ci_pipeline_statuses_updated(pipeline)

    expect(received_ids(by_path)).to eq([pipeline.to_gid.to_s])
    expect(received_ids(by_other_path)).to be_empty
  end

  it 'keeps reaching a subscriber by project path after the project is renamed' do
    by_path = subscribe(%(projectFullPath: "#{project.full_path}"))

    project.update!(path: "#{project.path}-renamed")
    GraphqlTriggers.ci_pipeline_statuses_updated(pipeline.reload)

    expect(received_ids(by_path)).to eq([pipeline.to_gid.to_s])
  end
end
