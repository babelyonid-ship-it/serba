# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ContainerTagEntity, feature_category: :container_registry do
  let(:project) { build_stubbed(:project) }
  let(:user) { build_stubbed(:user) }
  let(:repository) { build_stubbed(:container_repository, name: 'image', project: project) }
  let(:entity) { described_class.new(tag, request: request) }
  let(:request) { EntityRequest.new(project: project, current_user: user) }
  let(:tag) { repository.tag('test') }

  subject(:serialized_tag) { entity.as_json }

  before do
    stub_container_registry_config(enabled: true)
    stub_container_registry_tags(repository: /image/, tags: %w[test], with_manifest: true)
  end

  it 'exposes required informations' do
    expect(serialized_tag).to include(:name, :location, :revision, :short_revision, :total_size, :created_at)
  end

  context 'when user can manage repositories' do
    before do
      stub_member_access_level(project, developer: user)
    end

    it 'exposes destroy_path' do
      expect(serialized_tag).to include(:destroy_path)
    end
  end

  context 'when user cannot manage repositories' do
    it 'does not expose destroy_path' do
      expect(serialized_tag).not_to include(:destroy_path)
    end
  end
end
