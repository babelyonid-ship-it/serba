# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.duoChatUnavailableReason', feature_category: :duo_chat do
  include GraphqlHelpers
  using RSpec::Parameterized::TableSyntax

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, :private) }
  let_it_be(:project) { create(:project, :private, group: group) }
  let_it_be(:other_project) { create(:project, :private) }
  let_it_be(:other_group) { create(:group, :private) }

  let(:current_user) { user }
  let(:arguments) { {} }
  let(:query) { graphql_query_for(:duo_chat_unavailable_reason, arguments) }

  before_all do
    group.add_developer(user)
  end

  subject(:request) { post_graphql(query, current_user: current_user) }

  def reason
    graphql_data['duoChatUnavailableReason']
  end

  def expect_check(value, **container)
    check = instance_double(::DuoChatPanel::UnavailableReason, execute: value)

    expect(::DuoChatPanel::UnavailableReason).to receive(:new)
      .with(user: user, project: nil, group: nil, **container).and_return(check)
  end

  context 'when the user is not authenticated' do
    let(:current_user) { nil }

    it 'returns null' do
      expect(::DuoChatPanel::UnavailableReason).not_to receive(:new)

      request

      expect(graphql_errors).to be_nil
      expect(reason).to be_nil
    end
  end

  describe 'the reason' do
    let(:arguments) { { project_id: global_id_of(project) } }

    where(:value, :enum_value) do
      nil                              | 'NONE'
      :duo_turned_off                  | 'DUO_TURNED_OFF'
      :identity_verification_required  | 'IDENTITY_VERIFICATION_REQUIRED'
      :subscription_expired            | 'SUBSCRIPTION_EXPIRED'
      :default_namespace_missing       | 'DEFAULT_NAMESPACE_MISSING'
      :trial_expired                   | 'TRIAL_EXPIRED'
      :trial_pending                   | 'TRIAL_PENDING'
      :access_denied                   | 'ACCESS_DENIED'
    end

    with_them do
      it 'is the one of the panel for the project' do
        expect_check(value, project: project)

        request

        expect(graphql_errors).to be_nil
        expect(reason).to eq(enum_value)
      end
    end
  end

  context 'with a group' do
    let(:arguments) { { group_id: global_id_of(group) } }

    it 'checks the group' do
      expect_check(:trial_pending, group: group)

      request

      expect(reason).to eq('TRIAL_PENDING')
    end
  end

  context 'without a project or group' do
    it 'checks the user alone' do
      expect_check(nil)

      request

      expect(graphql_errors).to be_nil
      expect(reason).to eq('NONE')
    end
  end

  context 'with a project and a group' do
    let(:arguments) { { project_id: global_id_of(project), group_id: global_id_of(group) } }

    it 'returns an error' do
      request

      expect(graphql_errors).to include(
        a_hash_including('message' => a_string_including('Only one of [projectId, groupId] arguments is allowed'))
      )
    end
  end

  describe 'a project or group the user cannot read' do
    where(:case_name, :arguments) do
      'a private project'  | lazy { { project_id: global_id_of(other_project) } }
      'a missing project'  | lazy { { project_id: "gid://gitlab/Project/#{non_existing_record_id}" } }
      'a private group'    | lazy { { group_id: global_id_of(other_group) } }
      'a missing group'    | lazy { { group_id: "gid://gitlab/Group/#{non_existing_record_id}" } }
    end

    with_them do
      it 'returns the same error and checks nothing' do
        expect(::DuoChatPanel::UnavailableReason).not_to receive(:new)

        request

        expect(graphql_errors).to contain_exactly(
          a_hash_including('message' => Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
        )
        expect(reason).to be_nil
      end
    end
  end

  context 'without stubs' do
    context 'when GitLab Duo is turned off for the project' do
      let(:arguments) { { project_id: global_id_of(project) } }

      before do
        project.project_setting.update!(duo_features_enabled: false)
      end

      it 'returns DUO_TURNED_OFF' do
        request

        expect(reason).to eq('DUO_TURNED_OFF')
      end
    end

    context 'when the user has no access to GitLab Duo Chat' do
      it 'returns ACCESS_DENIED' do
        request

        expect(reason).to eq('ACCESS_DENIED')
      end
    end

    describe 'a user with little or no membership' do
      let_it_be(:public_project) { create(:project, :public) }
      let_it_be(:internal_project) { create(:project, :internal) }
      let_it_be(:guest) { create(:user, guest_of: public_project) }
      let_it_be(:non_member) { create(:user) }

      where(:case_name, :current_user, :container) do
        'a guest of a public project'         | ref(:guest)      | ref(:public_project)
        'a non-member of a public project'    | ref(:non_member) | ref(:public_project)
        'a non-member of an internal project' | ref(:non_member) | ref(:internal_project)
      end

      with_them do
        let(:arguments) { { project_id: global_id_of(container) } }

        it 'returns the reason of that user alone' do
          request

          expect(graphql_errors).to be_nil
          expect(reason).to eq('ACCESS_DENIED')
        end
      end

      describe 'a group' do
        let_it_be(:public_group) { create(:group, :public) }
        let_it_be(:parent_group) { create(:group, :private) }
        let_it_be(:project_member) { create(:user, guest_of: create(:project, :private, group: parent_group)) }

        context 'when a non-member asks for a public group' do
          let(:current_user) { non_member }
          let(:arguments) { { group_id: global_id_of(public_group) } }

          it 'returns the reason of that user alone' do
            request

            expect(graphql_errors).to be_nil
            expect(reason).to eq('ACCESS_DENIED')
          end
        end

        context 'when a member of a project in a private group asks for the group' do
          let(:current_user) { project_member }
          let(:arguments) { { group_id: global_id_of(parent_group) } }

          it 'does not return the state of the group' do
            request

            expect(graphql_errors).to contain_exactly(
              a_hash_including('message' => Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
            )
            expect(reason).to be_nil
          end
        end
      end

      context 'when the project is private' do
        let(:current_user) { non_member }
        let(:arguments) { { project_id: global_id_of(project) } }

        before do
          project.project_setting.update!(duo_features_enabled: false)
        end

        it 'does not return the setting of the project' do
          request

          expect(graphql_errors).to contain_exactly(
            a_hash_including('message' => Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
          )
          expect(reason).to be_nil
        end
      end
    end

    context 'with a token that lacks the required scope' do
      let(:pat) { create(:personal_access_token, user: user, scopes: %w[read_user]) }

      it 'rejects the request' do
        expect(::DuoChatPanel::UnavailableReason).not_to receive(:new)

        post_graphql(query, token: { personal_access_token: pat })

        expect(graphql_errors).to contain_exactly(a_hash_including('message' => 'Invalid token'))
      end
    end

    context 'with an OAuth token that holds only the ai_workflows scope' do
      let_it_be(:oauth_token) { create(:oauth_access_token, user: user, scopes: [:ai_workflows]) }

      where(:container) { [:project, :group] }

      with_them do
        let(:arguments) { { "#{container}_id": global_id_of(public_send(container)) } }

        it 'returns the reason' do
          post_graphql(query, token: { oauth_access_token: oauth_token })

          expect(graphql_errors).to be_nil
          expect(reason).to eq('ACCESS_DENIED')
        end
      end
    end

    describe 'granular token permissions' do
      let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

      context 'with a project boundary' do
        let(:arguments) { { project_id: global_id_of(project) } }

        it_behaves_like 'authorizing granular token permissions for GraphQL', :read_duo_chat_availability do
          let(:boundary_object) { project }
        end
      end

      context 'with a group boundary' do
        let(:arguments) { { group_id: global_id_of(group) } }

        it_behaves_like 'authorizing granular token permissions for GraphQL', :read_duo_chat_availability do
          let(:boundary_object) { group }
        end
      end

      context 'with the user boundary' do
        it_behaves_like 'authorizing granular token permissions for GraphQL', :read_duo_chat_availability do
          let(:boundary_object) { :user }
        end
      end

      context 'when the token holds the permission for the user alone' do
        let(:pat) do
          create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(:user),
            permissions: :read_duo_chat_availability)
        end

        where(:case_name, :arguments) do
          'a project of the user' | lazy { { project_id: global_id_of(project) } }
          'a group of the user'   | lazy { { group_id: global_id_of(group) } }
          'a private project'     | lazy { { project_id: global_id_of(other_project) } }
          'a missing project'     | lazy { { project_id: "gid://gitlab/Project/#{non_existing_record_id}" } }
          'a private group'       | lazy { { group_id: global_id_of(other_group) } }
          'a missing group'       | lazy { { group_id: "gid://gitlab/Group/#{non_existing_record_id}" } }
        end

        with_them do
          it 'returns null without an error, whether or not the project or group exists' do
            expect(::DuoChatPanel::UnavailableReason).not_to receive(:new)

            request

            expect(graphql_errors).to be_nil
            expect(reason).to be_nil
          end
        end
      end
    end
  end
end
