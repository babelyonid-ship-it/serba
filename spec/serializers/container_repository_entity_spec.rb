# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ContainerRepositoryEntity, feature_category: :container_registry do
  let(:project) { build_stubbed(:project) }
  let(:user) { build_stubbed(:user) }
  let(:repository) { build_stubbed(:container_repository, project: project) }
  let(:entity) { described_class.new(repository, request: request) }
  let(:request) { EntityRequest.new(project: project, current_user: user) }

  subject(:entity_json) { entity.as_json }

  before do
    stub_container_registry_config(enabled: true)
    stub_container_registry_tags(repository: :any, tags: %w[stable latest])
  end

  it 'exposes required informations' do
    expect(entity_json).to include(:id, :path, :location, :tags_path, :tags_count)
  end

  context 'when project is not preset in the request' do
    before do
      allow(request).to receive_messages(respond_to?: false, project: nil)
    end

    it 'uses project from the object' do
      expect(request.project).not_to equal(project)
      expect(entity_json).to include(:tags_path)
    end
  end

  context 'when user can manage repositories' do
    before do
      stub_member_access_level(project, developer: user)
    end

    it 'exposes destroy_path' do
      expect(entity_json).to include(:destroy_path)
    end
  end

  context 'when user cannot manage repositories' do
    it 'does not expose destroy_path' do
      expect(entity_json).not_to include(:destroy_path)
    end
  end
end
