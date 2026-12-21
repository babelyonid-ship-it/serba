# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::Entities::BasicProjectDetails, feature_category: :api do
  let_it_be(:project_with_repository_restriction) { create(:project, :public, :repository_private) }
  let(:member_user) { project_with_repository_restriction.first_owner }

  subject(:output) { described_class.new(project, current_user: current_user).as_json }

  describe '#default_branch' do
    let(:current_user) { member_user }
    let(:project) { project_with_repository_restriction }

    it 'delegates to Project#default_branch_or_main' do
      expect(project).to receive(:default_branch_or_main).twice.and_call_original

      expect(output).to include(default_branch: project.default_branch_or_main)
    end

    context 'when the project is a pending fork' do
      let_it_be(:project) { create(:project, :import_scheduled) }
      let(:current_user) { project.first_owner }

      before_all do
        project.create_import_data(data: { fork_branch: 'feature' })
      end

      it 'exposes the branch the fork will end up with' do
        expect(output).to include(default_branch: 'feature')
      end
    end

    context 'anonymous user' do
      let(:current_user) { nil }

      it 'is not included' do
        expect(output).not_to include(:default_branch)
      end
    end
  end

  describe '#topics' do
    let_it_be(:project) { create(:project, :public, topic_list: 'topic1, topic2') }

    context 'when project_topics_require_authentication is disabled' do
      let(:current_user) { nil }

      it 'exposes topics' do
        expect(output).to include(topics: %w[topic1 topic2], tag_list: %w[topic1 topic2])
      end
    end

    context 'when project_topics_require_authentication is enabled' do
      before do
        stub_application_setting(project_topics_require_authentication: true)
      end

      context 'with an anonymous user' do
        let(:current_user) { nil }

        it 'exposes empty topics' do
          expect(output).to include(topics: [], tag_list: [])
        end
      end

      context 'with an authenticated user' do
        let(:current_user) { create(:user) }

        it 'exposes topics' do
          expect(output).to include(topics: %w[topic1 topic2], tag_list: %w[topic1 topic2])
        end
      end

      context 'without a current_user option' do
        it 'exposes empty topics' do
          expect(described_class.new(project).as_json).to include(topics: [], tag_list: [])
        end

        it 'exposes topics when the request carries an authenticated user' do
          request = EntityRequest.new(current_user: build_stubbed(:user))

          expect(described_class.new(project, request: request).as_json).to include(topics: %w[topic1 topic2])
        end

        it 'exposes topics, but no other user-dependent fields, when topic_reader is set', :enable_admin_mode do
          output = described_class.new(project, topic_reader: create(:user, :admin)).as_json

          expect(output).to include(topics: %w[topic1 topic2])
          expect(output).not_to include(:repository_storage)
        end

        it 'exposes topics when skip_topic_authorization is set' do
          expect(described_class.new(project, skip_topic_authorization: true).as_json)
            .to include(topics: %w[topic1 topic2])
        end
      end
    end
  end

  describe '#readme_url #forks_count' do
    using RSpec::Parameterized::TableSyntax
    let_it_be(:non_member_user) { create(:user) } # Creates a fresh user that is why it is not the member of the project

    context 'public project with repository is accessible by the user' do
      let_it_be(:project_without_restriction) { create(:project, :public) }

      where(:current_user, :project) do
        ref(:member_user)     | ref(:project_without_restriction)
        ref(:non_member_user) | ref(:project_without_restriction)
        nil                   | ref(:project_without_restriction)
        ref(:member_user)     | ref(:project_with_repository_restriction)
      end

      with_them do
        it 'exposes readme_url and forks_count' do
          expect(output).to include readme_url: project.readme_url, forks_count: 0
        end
      end

      context 'when the project has a fork' do
        include ProjectForksHelper

        let(:current_user) { non_member_user }
        let(:project) { create(:project, :public) }

        before do
          fork_project(project)
        end

        it 'exposes the number of forks' do
          expect(output).to include forks_count: 1
        end
      end
    end

    context 'public project with repository is not accessible by the user' do
      where(:current_user, :project) do
        ref(:non_member_user) | ref(:project_with_repository_restriction)
        nil                   | ref(:project_with_repository_restriction)
      end

      with_them do
        it 'does not expose readme_url and forks_count' do
          expect(output).not_to include :readme_url, :forks_count
        end
      end
    end
  end

  describe '#repository_storage' do
    let_it_be(:project) { build(:project, :public) }

    context 'with anonymous user' do
      let_it_be(:current_user) { nil }

      it 'is not included' do
        expect(output).not_to include(:repository_storage)
      end
    end

    context 'with normal user' do
      let_it_be(:current_user) { create(:user) }

      it 'is not included' do
        expect(output).not_to include(:repository_storage)
      end
    end

    context 'with admin user' do
      let_it_be(:current_user) { create(:user, :admin) }

      it 'is included', :enable_admin_mode do
        expect(output).to include repository_storage: project.repository_storage
      end
    end
  end

  describe '#visibility' do
    let_it_be(:public_project) { create(:project, :public) }
    let_it_be(:private_project) { create(:project, :private) }
    let_it_be(:internal_project) { create(:project, :internal) }

    context 'with public project' do
      let(:project) { public_project }
      let(:current_user) { nil }

      it 'exposes visibility as public' do
        expect(output).to include visibility: 'public'
      end
    end

    context 'with private project' do
      let(:project) { private_project }
      let(:current_user) { project.first_owner }

      it 'exposes visibility as private' do
        expect(output).to include visibility: 'private'
      end
    end

    context 'with internal project' do
      let(:project) { internal_project }
      let(:current_user) { project.first_owner }

      it 'exposes visibility as internal' do
        expect(output).to include visibility: 'internal'
      end
    end
  end
end
