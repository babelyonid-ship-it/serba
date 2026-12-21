# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::ProjectResolver do
  include GraphqlHelpers

  it_behaves_like 'a resolver that batch resolves by full path' do
    let_it_be(:entity1) { create(:project) }
    let_it_be(:entity2) { create(:project) }
    let_it_be(:resolve_method) { :resolve_project }

    let(:max_resolve_queries) { 12 }
  end

  it 'preloads the policy data of all projects in one batch' do
    projects = create_list(:project, 2)

    expect(Preloaders::ProjectPolicyPreloader).to receive(:new)
      .once.with(match_array(projects), anything).and_call_original

    batch_sync { projects.map { |project| resolve_project(project.full_path) } }
  end

  it 'skips the policy preload for a single project' do
    project = create(:project)

    expect(Preloaders::ProjectPolicyPreloader).not_to receive(:new)

    batch_sync { resolve_project(project.full_path) }
  end

  it 'does not increase complexity depending on number of load limits' do
    field1 = Types::BaseField.new(name: 'test', type: GraphQL::Types::String, resolver_class: described_class, null: false, max_page_size: 100)
    field2 = Types::BaseField.new(name: 'test', type: GraphQL::Types::String, resolver_class: described_class, null: false, max_page_size: 1)

    expect(field1.complexity.call({}, {}, 1)).to eq 2
    expect(field2.complexity.call({}, {}, 1)).to eq 2
  end

  def resolve_project(full_path)
    resolve(described_class, args: { full_path: full_path })
  end
end
