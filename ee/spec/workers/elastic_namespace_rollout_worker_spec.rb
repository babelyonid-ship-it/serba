# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ElasticNamespaceRolloutWorker, :saas, feature_category: :global_search do
  before_all do
    create(:gitlab_subscription, hosted_plan: create(:ultimate_plan))
  end

  it 'does nothing' do
    expect { described_class.new.perform('ultimate', 100, 'rollout') }
      .not_to change { ElasticsearchIndexedNamespace.count }
  end
end
