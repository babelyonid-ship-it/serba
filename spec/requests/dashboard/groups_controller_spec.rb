# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Dashboard::GroupsController, feature_category: :groups_and_projects do
  include ExternalAuthorizationServiceHelpers

  let_it_be(:user) { create(:user) }

  before do
    sign_in(user)
  end

  def group_ids_in(tree)
    tree.flat_map { |group| [group['id']] + group_ids_in(group['children'] || []) }
  end

  it 'renders group trees' do
    expect(described_class).to include(GroupTree)
  end

  describe 'GET /dashboard/groups' do
    it 'only includes groups the user is a member of' do
      member_of_group = create(:group)
      member_of_group.add_developer(user)
      create(:group, :public)

      get dashboard_groups_path(format: :json)

      expect(group_ids_in(json_response)).to contain_exactly(member_of_group.id)
    end

    context 'when rendering an expanded hierarchy with public groups you are not a member of' do
      let_it_be(:top_level_result) { create(:group, name: 'chef-top', maintainers: user) }
      let_it_be(:top_level_a) { create(:group, name: 'top-a', maintainers: user) }
      let_it_be(:sub_level_result_a) { create(:group, name: 'chef-sub-a', parent: top_level_a) }
      let_it_be(:other_group) { create(:group, name: 'other') }

      it 'renders only groups the user is a member of when searching hierarchy correctly', :aggregate_failures do
        get dashboard_groups_path(format: :json), params: { filter: 'chef' }

        expect(response).to have_gitlab_http_status(:ok)
        all_groups = [top_level_result, top_level_a, sub_level_result_a]
        expect(group_ids_in(json_response)).to match_array(all_groups.map(&:id))
      end
    end

    # Namespace.search defaults to include_parents: false, which the tree relied on when
    # it searched the relation itself. Moving the term into the finder must not widen this
    # to full-path matching.
    describe 'matching semantics' do
      let_it_be(:matching_parent) { create(:group, name: 'chef-parent', owners: user) }
      let_it_be(:unmatching_child) { create(:group, name: 'unrelated', parent: matching_parent) }

      %w[on off].each do |flag_state|
        context "with the advanced finder flag #{flag_state}" do
          before do
            stub_feature_flags(namespaces_advanced_groups_finder: flag_state == 'on')
          end

          it 'does not return a descendant whose own name does not match', :aggregate_failures do
            get dashboard_groups_path(format: :json), params: { filter: 'chef' }

            expect(group_ids_in(json_response)).to include(matching_parent.id)
            expect(group_ids_in(json_response)).not_to include(unmatching_child.id)
          end
        end
      end
    end

    describe 'finder selection' do
      # The filter is passed to the finder as `search` so it can be served from
      # Elasticsearch, rather than applied to the relation afterwards by GroupTree.
      context 'when the advanced finder flag is enabled' do
        before do
          stub_feature_flags(namespaces_advanced_groups_finder: true)
        end

        it 'uses Namespaces::GroupsFinder and passes the filter as search', :aggregate_failures do
          expect(::Namespaces::GroupsFinder).to receive(:new)
            .with(user, hash_including(search: 'chef', search_include_parents: false))
            .and_call_original

          get dashboard_groups_path(format: :json), params: { filter: 'chef' }

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      # namespaces_advanced_groups_finder is already fully enabled, so this flag is the
      # one that actually gates the rollout.
      context 'when group_children_advanced_finder is disabled' do
        let_it_be(:chef_group) { create(:group, name: 'chef-group', owners: user) }
        let_it_be(:other_group) { create(:group, name: 'unrelated', owners: user) }

        before do
          stub_feature_flags(group_children_advanced_finder: false)
        end

        it 'uses GroupsFinder and still filters', :aggregate_failures do
          expect(::Namespaces::GroupsFinder).not_to receive(:new)

          get dashboard_groups_path(format: :json), params: { filter: 'chef' }

          expect(response).to have_gitlab_http_status(:ok)
          expect(group_ids_in(json_response)).to include(chef_group.id)
          expect(group_ids_in(json_response)).not_to include(other_group.id)
        end
      end

      context 'when the advanced finder flag is disabled' do
        let_it_be(:chef_group) { create(:group, name: 'chef-group', owners: user) }
        let_it_be(:other_group) { create(:group, name: 'unrelated', owners: user) }

        before do
          stub_feature_flags(namespaces_advanced_groups_finder: false)
        end

        it 'uses GroupsFinder and still filters', :aggregate_failures do
          expect(::Namespaces::GroupsFinder).not_to receive(:new)

          get dashboard_groups_path(format: :json), params: { filter: 'chef' }

          expect(response).to have_gitlab_http_status(:ok)
          expect(group_ids_in(json_response)).to include(chef_group.id)
          expect(group_ids_in(json_response)).not_to include(other_group.id)
        end
      end
    end

    it 'works when the external authorization service is enabled' do
      enable_external_authorization_service_check

      get dashboard_groups_path

      expect(response).to have_gitlab_http_status(:ok)
    end

    context 'with the active parameter' do
      let_it_be(:active_group, freeze: false) { create(:group, :public, developers: [user]) }
      let_it_be(:inactive_group, freeze: false) { create(:group, :archived, :public, developers: [user]) }

      let(:params) { {} }

      before do
        get dashboard_groups_path(format: :json), params: params
      end

      context 'when true' do
        let(:params) { { active: true } }

        it 'returns active group', :aggregate_failures do
          expect(group_ids_in(json_response)).to include(active_group.id)
          expect(group_ids_in(json_response)).not_to include(inactive_group.id)
        end
      end

      context 'when false' do
        let(:params) { { active: false } }

        it 'returns inactive group' do
          expect(group_ids_in(json_response)).to contain_exactly(inactive_group.id)
        end

        context 'when active group has inactive subgroup' do
          let_it_be(:active_subgroup, freeze: false) { create(:group, parent: active_group) }
          let_it_be(:inactive_subgroup, freeze: false) { create(:group, :archived, parent: active_group) }

          it 'returns inactive subgroup' do
            expect(group_ids_in(json_response)).to contain_exactly(inactive_group.id, inactive_subgroup.id)
          end
        end

        context 'when inactive group has subgroups' do
          let_it_be(:inactive_subgroup, freeze: false) { create(:group, parent: inactive_group) }
          let_it_be(:active_inactive_subgroup, freeze: false) { create(:group, :archived, parent: active_group) }

          it 'returns inactive subgroups' do
            expect(group_ids_in(json_response))
              .to contain_exactly(inactive_group.id, inactive_subgroup.id, active_inactive_subgroup.id)
          end
        end

        context "when filter matches lower-level subgroup" do
          let_it_be(:inactive_subgroup, freeze: false) { create(:group, :archived, parent: active_group) }
          let_it_be(:inactive_subsubgroup, freeze: false) { create(:group, parent: inactive_subgroup) }

          let(:params) { { active: false, filter: inactive_subsubgroup.name } }

          it 'returns inactive subgroup with its inactive parents', :aggregate_failures do
            expect(json_response.first['id']).to eq(inactive_subgroup.id)
            expect(json_response.first['children'].first['id']).to eq(inactive_subsubgroup.id)
          end
        end
      end
    end
  end
end
