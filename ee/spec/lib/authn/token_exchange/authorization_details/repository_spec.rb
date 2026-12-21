# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::TokenExchange::AuthorizationDetails::Repository, feature_category: :system_access do
  describe '.build' do
    let_it_be(:group) { create(:group) }
    let_it_be(:project) { create(:project, namespace: create(:group, parent: group)) }

    it 'names the repository by its repository_uuid, its project path and its top-level namespace, and no project ID' do
      repository_uuid = SecureRandom.uuid
      # A fresh copy: the let_it_be project and its loaded repository record are frozen.
      fresh_project = Project.find(project.id)
      create(:project_repository, project: fresh_project, repository_uuid: repository_uuid)

      details = described_class.build(Project.find(project.id), %w[read write])

      expect(details).to eq(
        type: 'gitlab_repository',
        actions: %w[read write],
        repository_uuid: repository_uuid,
        gl_project_path: project.full_path,
        root_namespace_id: group.id
      )
    end

    it "names a personal project's owner namespace as its top-level namespace" do
      personal_project = create(:project, namespace: create(:user, :with_namespace).namespace)
      create(:project_repository, project: personal_project, repository_uuid: SecureRandom.uuid)

      expect(described_class.build(Project.find(personal_project.id), %w[read]))
        .to include(root_namespace_id: personal_project.namespace.id)
    end

    context 'with a repository_uuid' do
      let(:fresh_project) { Project.find(project.id) }

      before do
        create(:project_repository, project: fresh_project, repository_uuid: SecureRandom.uuid)
      end

      it "carries the repository's egress limit" do
        egress_limit = { limit_bytes: 10, mode: 'hard', period: '2026-12' }
        allow(::Gitlab::GitEgressLimit).to receive(:for_project).with(fresh_project).and_return(egress_limit)

        expect(described_class.build(fresh_project, %w[read])).to include(egress_limit: egress_limit)
      end

      it 'leaves out an egress limit the plan does not have' do
        allow(::Gitlab::GitEgressLimit).to receive(:for_project).with(fresh_project).and_return(nil)

        expect(described_class.build(fresh_project, %w[read])).not_to have_key(:egress_limit)
      end
    end

    it 'names nothing for a repository without a repository_uuid' do
      expect(described_class.build(project, %w[read])).to be_nil
    end
  end
end
