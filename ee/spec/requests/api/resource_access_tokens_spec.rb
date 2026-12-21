# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::ResourceAccessTokens, feature_category: :system_access do
  let_it_be(:user) { create(:user) }

  before do
    stub_licensed_features(audit_events: true)

    # Creating a resource access token with audit events enabled executes ~101 queries
    # due to bot user creation, membership creation, and audit logging.
    #
    allow(Gitlab::QueryLimiting::Transaction).to receive(:threshold).and_return(110)
  end

  shared_examples 'audit event carries user agent' do |source_type|
    describe "POST /#{source_type}s/:id/access_tokens" do
      let(:path) { "/#{source_type}s/#{resource.id}/access_tokens" }
      let(:params) do
        { name: 'test', scopes: ['api'], expires_at: 1.month.from_now.to_date.iso8601 }
      end

      context 'when User-Agent header is present' do
        let(:raw_user_agent) { "Custom-User-Agent/1.0\nInjected" }
        let(:sanitized_user_agent) { 'Custom-User-Agent/1.0Injected' }

        it 'creates an audit event with the sanitized user agent', :aggregate_failures do
          expect do
            post api(path, user), params: params, headers: { 'User-Agent' => raw_user_agent }
          end.to change { AuditEventReader.count }.by(1)

          expect(response).to have_gitlab_http_status(:created)
          expect(AuditEventReader.where(author_id: user.id).last.details).to include(user_agent: sanitized_user_agent)
        end
      end

      context 'when User-Agent header is not present' do
        it 'creates an audit event without a user agent', :aggregate_failures do
          expect do
            post api(path, user), params: params
          end.to change { AuditEventReader.count }.by(1)

          expect(response).to have_gitlab_http_status(:created)
          expect(AuditEventReader.where(author_id: user.id).last.details).not_to have_key(:user_agent)
        end
      end
    end
  end

  context 'for project access tokens' do
    let_it_be(:group) { create(:group) }
    let_it_be(:resource) { create(:project, group: group) }

    before_all do
      resource.add_maintainer(user)
    end

    it_behaves_like 'audit event carries user agent', 'project'
  end

  context 'for group access tokens' do
    let_it_be(:resource) { create(:group) }

    before_all do
      resource.add_owner(user)
    end

    it_behaves_like 'audit event carries user agent', 'group'
  end

  context 'when listing the role of bot tokens' do
    let_it_be(:group) { create(:group, owners: user) }
    let_it_be(:project) { create(:project, group: group) }
    let_it_be(:member_role) { create(:member_role, :developer, namespace: group, name: 'Custom developer') }

    before do
      stub_licensed_features(custom_roles: true)
    end

    shared_examples 'exposing the role of bot tokens' do
      let(:path) { "/#{resource.class.name.underscore.pluralize}/#{resource.id}/access_tokens" }

      def create_bot_token(member_role: nil)
        bot = create(:user, :project_bot, bot_namespace: bot_namespace)
        resource.add_developer(bot).update!(member_role: member_role)
        create(:personal_access_token, user: bot)
      end

      def role_of(token)
        json_response.find { |t| t['id'] == token.id }
      end

      it 'exposes the custom role name as the role', :aggregate_failures do
        token = create_bot_token(member_role: member_role)

        get api(path, user)

        expect(response).to have_gitlab_http_status(:ok)
        expect(role_of(token)).to include('access_level' => Gitlab::Access::DEVELOPER, 'role' => 'Custom developer')
      end

      it 'exposes the default role name when the bot has no custom role', :aggregate_failures do
        token = create_bot_token

        get api(path, user)

        expect(response).to have_gitlab_http_status(:ok)
        expect(role_of(token)).to include('access_level' => Gitlab::Access::DEVELOPER, 'role' => 'Developer')
      end

      context 'when custom roles are not licensed' do
        before do
          stub_licensed_features(custom_roles: false)
        end

        # Matches the members page: an assigned custom role keeps its name after the license lapses.
        it 'still exposes the custom role name', :aggregate_failures do
          token = create_bot_token(member_role: member_role)

          get api(path, user)

          expect(response).to have_gitlab_http_status(:ok)
          expect(role_of(token)).to include('role' => 'Custom developer')
        end
      end

      it 'avoids N+1 queries for custom roles', :aggregate_failures do
        create_bot_token(member_role: member_role)
        get api(path, user) # warm-up

        control = ActiveRecord::QueryRecorder.new(skip_cached: false) { get api(path, user) }

        create_bot_token(member_role: member_role)

        expect { get api(path, user) }.not_to exceed_all_query_limit(control)
        expect(json_response.size).to eq(2)
      end
    end

    context 'with a group' do
      let(:resource) { group }
      let(:bot_namespace) { group }

      it_behaves_like 'exposing the role of bot tokens'
    end

    context 'with a project' do
      let(:resource) { project }
      let(:bot_namespace) { project.project_namespace }

      it_behaves_like 'exposing the role of bot tokens'
    end
  end
end
