# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'SecurityRefsUntrack', feature_category: :vulnerability_management do
  include GraphqlHelpers

  let_it_be(:project) { create(:project, :in_group) }
  let_it_be(:current_user) { create(:user, maintainer_of: project) }
  let_it_be_with_reload(:tracked_context) do
    create(:security_project_tracked_context, :tracked, project: project, is_default: false)
  end

  let(:ref_ids) { [tracked_context.to_global_id.to_s] }
  let(:mutation) { graphql_mutation(:security_refs_untrack, { ref_ids: ref_ids }, 'untrackedRefIds errors') }

  before do
    stub_licensed_features(security_dashboard: true)
  end

  context 'when a ref is not found' do
    let(:missing_gid) { "gid://gitlab/Security::ProjectTrackedContext/#{non_existing_record_id}" }
    let(:ref_ids) { [tracked_context.to_global_id.to_s, missing_gid] }

    it 'returns an error and untracks no ref', :aggregate_failures do
      expect { post_graphql_mutation(mutation, current_user: current_user) }
        .not_to change { ::Security::ProjectTrackedContext.count }

      expect_graphql_errors_to_include(/does not exist or you don't have permission/)
    end
  end

  context 'with a granular token' do
    it_behaves_like 'authorizing granular token permissions for GraphQL', :delete_security_project_tracked_ref do
      let(:user) { current_user }
      let(:boundary_object) { project }
      let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
    end

    context 'when a ref belongs to a project the token does not cover' do
      let_it_be(:other_project) { create(:project, maintainers: current_user) }
      let_it_be(:other_tracked_context) do
        create(:security_project_tracked_context, :tracked, project: other_project, is_default: false)
      end

      let(:ref_ids) { [tracked_context.to_global_id.to_s, other_tracked_context.to_global_id.to_s] }

      let(:pat) do
        create(:granular_pat, user: current_user, boundary: ::Authz::Boundary.for(project),
          permissions: ::Authz::PermissionGroups::Assignable
            .preferred_for_permission(:delete_security_project_tracked_ref).name)
      end

      it 'returns an access error and untracks no ref', :aggregate_failures do
        expect { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
          .not_to change { ::Security::ProjectTrackedContext.count }

        expect_graphql_errors_to_include(/requires a fine-grained personal access token/)
      end
    end
  end
end
