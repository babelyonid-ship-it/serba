# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GroupDescendantsFinder, feature_category: :groups_and_projects do
  let_it_be(:user) { create(:user) }

  let_it_be_with_reload(:group) { create(:group, owners: user) }

  let(:params) { {} }

  subject(:finder) do
    described_class.new(current_user: user, parent_group: group, params: params)
  end

  describe '#execute' do
    it 'includes projects' do
      project = create(:project, namespace: group, creator: user)

      expect(finder.execute).to contain_exactly(project)
    end

    context 'with an archived and an active project' do
      let_it_be(:archived_project) { create(:project, namespace: group, archived: true, creator: user) }
      let_it_be(:project) { create(:project, namespace: group, creator: user) }

      context 'when archived is `true`' do
        let(:params) { { archived: 'true' } }

        it 'includes archived projects' do
          expect(finder.execute).to contain_exactly(archived_project, project)
        end
      end

      context 'when archived is `only`' do
        let(:params) { { archived: 'only' } }

        it 'includes only archived projects' do
          expect(finder.execute).to contain_exactly(archived_project)
        end
      end
    end

    context 'when archived is `false`' do
      let(:params) { { archived: 'false' } }

      it 'does not include archived projects' do
        _archived_project = create(:project, :archived, namespace: group, creator: user)

        expect(finder.execute).to be_empty
      end
    end

    it 'does not include projects aimed for deletion' do
      _project_aimed_for_deletion =
        create(:project, :archived, marked_for_deletion_at: 2.days.ago, pending_delete: false)

      expect(finder.execute).to be_empty
    end

    context 'with a filter' do
      let(:params) { { filter: 'test' } }

      it 'includes only projects matching the filter' do
        _other_project = create(:project, namespace: group, creator: user)
        matching_project = create(:project, namespace: group, name: 'testproject', creator: user)

        expect(finder.execute).to contain_exactly(matching_project)
      end

      # descendant_groups now routes through Namespaces::GroupsFinder when the flag is on.
      # The two paths must agree, and the flag must be what gates the difference.
      describe 'subgroup results across both backends' do
        let_it_be(:matching_subgroup) { create(:group, parent: group, name: 'test-subgroup') }
        let_it_be(:nested_matching) { create(:group, parent: matching_subgroup, name: 'test-nested') }
        let_it_be(:unmatching_subgroup) { create(:group, parent: group, name: 'unrelated') }

        it 'returns the same subgroups with the flag on and off' do
          stub_feature_flags(namespaces_advanced_groups_finder: true)
          with_flag_on = finder.execute

          stub_feature_flags(namespaces_advanced_groups_finder: false)
          with_flag_off = described_class.new(
            current_user: user, parent_group: group, params: params
          ).execute

          expect(with_flag_on).to match_array(with_flag_off)
        end

        # An allowed filter the finder does not map is silently ignored by Elasticsearch,
        # so pin the exact param set this caller sends rather than an idealised one.
        it 'sends a param set the advanced finder can serve' do
          expect(::Namespaces::GroupsFinder).to receive(:new).with(
            user,
            hash_including(
              parent: group,
              include_parent_descendants: true,
              all_available: true,
              search: 'test',
              search_include_parents: false
            )
          ).and_call_original

          finder.execute
        end

        %w[on off].each do |flag_state|
          context "with the advanced finder flag #{flag_state}" do
            before do
              stub_feature_flags(namespaces_advanced_groups_finder: flag_state == 'on')
            end

            it 'matches descendants at any depth but not by full path' do
              expect(finder.execute).to include(matching_subgroup, nested_matching)
              expect(finder.execute).not_to include(unmatching_subgroup)
            end
          end
        end

        # namespaces_advanced_groups_finder is already fully enabled, so this flag is the
        # one that actually gates the rollout of the changed PostgreSQL fallback query.
        context 'when group_children_advanced_finder is disabled' do
          before do
            stub_feature_flags(group_children_advanced_finder: false)
          end

          it 'keeps the legacy query and returns the same subgroups' do
            expect(::Namespaces::GroupsFinder).not_to receive(:new)

            expect(finder.execute).to include(matching_subgroup, nested_matching)
            expect(finder.execute).not_to include(unmatching_subgroup)
          end
        end
      end
    end

    context 'with active parameter' do
      let_it_be(:active_subgroup) { create(:group, parent: group) }
      let_it_be(:active_project) { create(:project, group: group, creator: user) }

      let_it_be(:inactive_subgroup) { create(:group, :archived, parent: group) }
      let_it_be(:inactive_project) { create(:project, :archived, group: group, creator: user) }

      subject { finder.execute }

      context 'when true' do
        let(:params) { { active: true } }

        it 'returns active children' do
          is_expected.to contain_exactly(active_subgroup, active_project)
        end
      end

      context 'when false' do
        let(:params) { { active: false } }

        it 'returns inactive children' do
          is_expected.to include(inactive_subgroup, inactive_project)
          is_expected.not_to include(active_subgroup, active_project)
        end

        context 'when group_children_advanced_finder is disabled' do
          before do
            stub_feature_flags(group_children_advanced_finder: false)
          end

          it 'returns inactive children' do
            is_expected.to include(inactive_subgroup, inactive_project)
            is_expected.not_to include(active_subgroup, active_project)
          end
        end

        context 'when subgroup is inactive' do
          let_it_be(:inactive_subgroup_subgroup) { create(:group, parent: inactive_subgroup) }
          let_it_be(:inactive_subgroup_project) { create(:project, group: inactive_subgroup, creator: user) }

          it 'returns all children' do
            is_expected.to include(inactive_subgroup_subgroup, inactive_subgroup_project)
          end
        end

        context 'when subgroup is active' do
          let_it_be(:active_subgroup_active_subgroup) { create(:group, parent: active_subgroup) }
          let_it_be(:active_subgroup_active_project) { create(:project, group: active_subgroup, creator: user) }

          let_it_be(:active_subgroup_inactive_subgroup) { create(:group, :archived, parent: active_subgroup) }
          let_it_be(:active_subgroup_inactive_project) do
            create(:project, :archived, group: active_subgroup, creator: user)
          end

          it 'returns inactive descendant', :aggregate_failures do
            is_expected.to include(active_subgroup_inactive_subgroup, active_subgroup_inactive_project)
            is_expected.not_to include(active_subgroup_active_subgroup, active_subgroup_active_project)
          end
        end

        context 'when matched descendant has inactive ancestor' do
          let_it_be(:inactive_descendant) { create(:group, parent: inactive_subgroup) }

          # Filter and page size params ensure only the leaf descendant matches the query,
          # so any ancestors must be there due to preloading, not because they happen to be
          # a part of the initial results.
          let(:params) { { active: false, filter: inactive_descendant.name, per_page: 1 } }

          it 'preloads inactive ancestor' do
            is_expected.to contain_exactly(inactive_descendant, inactive_subgroup)
          end
        end

        context 'when matches descendant has active ancestor' do
          let_it_be(:inactive_descendant) { create(:group, :archived, parent: active_subgroup) }

          # Filter and page size params ensure only the leaf descendant matches the query,
          # so any ancestors must be there due to preloading, not because they happen to be
          # a part of the initial results.
          let(:params) { { active: false, filter: inactive_descendant.name, per_page: 1 } }

          it 'does not preload active ancestor' do
            is_expected.to contain_exactly(inactive_descendant)
          end
        end
      end
    end

    context 'when sorting by name' do
      let_it_be(:project1) { create(:project, namespace: group, name: 'a', path: 'project-a', creator: user) }
      let_it_be(:project2) { create(:project, namespace: group, name: 'z', path: 'project-z', creator: user) }
      let(:params) { { sort: 'name_asc' } }

      context 'without a sort param' do
        let(:params) { {} }

        it 'sorts elements by name as default' do
          expect(finder.execute).to eq([project1, project2])
        end
      end

      it 'sorts elements by name' do
        expect(finder.execute).to eq(
          [
            project1,
            project2
          ]
        )
      end

      context 'with nested groups' do
        let_it_be(:subgroup1) { create(:group, parent: group, name: 'a', path: 'sub-a') }
        let_it_be(:subgroup2) { create(:group, parent: group, name: 'z', path: 'sub-z') }

        it 'sorts elements by name' do
          expect(finder.execute).to eq(
            [
              subgroup1,
              subgroup2,
              project1,
              project2
            ]
          )
        end
      end
    end

    it 'does not include projects shared with the group' do
      project = create(:project, namespace: group, creator: user)
      other_project = create(:project)
      other_project.project_group_links.create!(
        group: group,
        group_access: Gitlab::Access::MAINTAINER
      )

      expect(finder.execute).to contain_exactly(project)
    end
  end

  context 'with shared groups' do
    let_it_be(:other_group) { create(:group) }
    let_it_be(:shared_group_link) do
      create(
        :group_group_link,
        shared_group: group,
        shared_with_group: other_group
      )
    end

    context 'without common ancestor' do
      it { expect(finder.execute).to be_empty }
    end

    context 'with common ancestor' do
      let_it_be(:common_ancestor) { create(:group) }
      let_it_be(:other_group) { create(:group, parent: common_ancestor) }
      let_it_be(:group) { create(:group, parent: common_ancestor) }

      context 'when querying under the common ancestor' do
        it { expect(finder.execute).to be_empty }
      end

      context 'when querying the common ancestor' do
        subject(:finder) do
          described_class.new(current_user: user, parent_group: common_ancestor, params: params)
        end

        it 'contains shared subgroups' do
          expect(finder.execute).to contain_exactly(group, other_group)
        end
      end
    end
  end

  describe 'visibility of searched subgroups' do
    let_it_be(:root) { create(:group, :public) }
    let_it_be_with_reload(:parent) { create(:group, :public, parent: root) }
    let_it_be(:public_match) { create(:group, :public, parent: parent, name: 'match-public') }
    let_it_be(:private_match) { create(:group, :private, parent: parent, name: 'match-private') }
    let_it_be(:current_user) { user }

    let(:finder) { described_class.new(current_user: current_user, parent_group: parent, params: { filter: 'match' }) }

    before do
      stub_feature_flags(group_children_advanced_finder: false)
    end

    context 'when the user is a guest of the parent group' do
      let_it_be(:current_user) { create(:user, guest_of: parent) }

      context 'when the user is a member of the parent group' do
        it 'returns private descendants without loading the authorized groups' do
          expect(GroupsFinder).not_to receive(:new)

          expect(finder.execute).to contain_exactly(public_match, private_match)
        end

        context 'when groups_finder_parent_member_fast_path is disabled' do
          before do
            stub_feature_flags(groups_finder_parent_member_fast_path: false)
          end

          it 'returns private descendants through the authorized groups' do
            expect(GroupsFinder).to receive(:new).and_call_original

            expect(finder.execute).to contain_exactly(public_match, private_match)
          end
        end
      end

      context 'when a descendant below the direct children matches' do
        let_it_be(:nested_match) { create(:group, :public, parent: public_match, name: 'match-nested') }

        it 'returns the nested match' do
          expect(finder.execute).to include(nested_match)
        end

        context 'when the filter is not a String' do
          where(:filter) do
            [[['match']], [{ 'match' => 'match' }], [1]]
          end

          with_them do
            let(:finder) do
              described_class.new(current_user: current_user, parent_group: parent, params: { filter: filter })
            end

            it 'lists only the direct children' do
              expect(finder.execute).to contain_exactly(public_match, private_match)
            end
          end
        end
      end
    end

    context 'when the user inherits membership from an ancestor' do
      let_it_be(:current_user) { create(:user, guest_of: root) }

      it 'returns private descendants without loading the authorized groups' do
        expect(GroupsFinder).not_to receive(:new)

        expect(finder.execute).to contain_exactly(public_match, private_match)
      end
    end

    context 'when the user is not a member' do
      it 'excludes private descendants' do
        expect(finder.execute).to contain_exactly(public_match)
      end
    end

    context 'when the user only requested access to the parent group' do
      before_all do
        create(:group_member, :guest, :access_request, source: parent, user: current_user)
      end

      it 'excludes private descendants' do
        expect(finder.execute).to contain_exactly(public_match)
      end
    end

    context 'when the user is invited to the parent group' do
      before_all do
        create(:group_member, :guest, :invited, source: parent, invite_email: current_user.email)
      end

      it 'excludes private descendants' do
        expect(finder.execute).to contain_exactly(public_match)
      end
    end

    context 'when the user owns the organization without being a member' do
      let_it_be(:current_user) { create(:user, owner_of: parent.organization) }

      it 'excludes private descendants' do
        expect(finder.execute).to contain_exactly(public_match)
      end
    end

    context 'when there is no user' do
      let(:current_user) { nil }

      it 'excludes private descendants' do
        expect(finder.execute).to contain_exactly(public_match)
      end
    end
  end

  context 'with nested groups' do
    let_it_be(:project) { create(:project, namespace: group, creator: user) }
    let_it_be_with_reload(:subgroup) { create(:group, :private, parent: group) }
    let_it_be(:other_user) { create(:user) }

    describe '#execute' do
      it 'contains projects and subgroups' do
        expect(finder.execute).to contain_exactly(subgroup, project)
      end

      context 'with a public and a visible private subgroup' do
        let_it_be(:public_subgroup) { create(:group, :public, parent: group, path: 'public-group') }
        let_it_be(:other_subgroup) do
          create(:group, :private, parent: group, path: 'visible-private-group', developers: other_user)
        end

        it 'does not include subgroups the user does not have access to' do
          subgroup.update!(visibility_level: Gitlab::VisibilityLevel::PRIVATE)

          finder = described_class.new(current_user: other_user, parent_group: group)

          expect(finder.execute).to contain_exactly(public_subgroup, other_subgroup)
        end

        it 'only includes public groups when no user is given' do
          finder = described_class.new(current_user: nil, parent_group: group)

          expect(finder.execute).to contain_exactly(public_subgroup)
        end
      end

      context 'when archived is `true`' do
        let(:params) { { archived: 'true' } }

        it 'includes archived projects in the count of subgroups' do
          create(:project, namespace: subgroup, archived: true, creator: user)

          expect(finder.execute.first.preloaded_project_count).to eq(1)
        end
      end

      context 'with a filter' do
        let(:params) { { filter: 'test' } }

        it 'contains only matching projects and subgroups' do
          matching_project = create(:project, namespace: group, name: 'Testproject', creator: user)
          matching_subgroup = create(:group, name: 'testgroup', parent: group)

          expect(finder.execute).to contain_exactly(matching_subgroup, matching_project)
        end

        it 'does not include subgroups the user does not have access to' do
          _invisible_subgroup = create(:group, :private, parent: group, name: 'test1')
          other_subgroup = create(:group, :private, parent: group, name: 'test2', developers: other_user)
          public_subgroup = create(:group, :public, parent: group, name: 'test3')
          other_subsubgroup = create(:group, :private, parent: other_subgroup, name: 'test4')

          finder = described_class.new(
            current_user: other_user,
            parent_group: group,
            params: params
          )

          expect(finder.execute).to contain_exactly(other_subgroup, public_subgroup, other_subsubgroup)
        end

        context 'with page param' do
          let_it_be(:params) { { page: 2, per_page: 1, filter: 'test' } }
          let_it_be(:matching_subgroup1) { create(:group, :private, name: 'testgroup1', parent: group) }
          let_it_be(:matching_subgroup2) { create(:group, :private, name: 'testgroup2', parent: group) }

          it 'does not include items from previous pages' do
            expect(finder.execute).to contain_exactly(matching_subgroup2)
          end
        end

        context 'with matching children' do
          it 'includes a group that has a subgroup matching the query and its parent' do
            matching_subgroup = create(:group, :private, name: 'testgroup', parent: subgroup)

            expect(finder.execute).to contain_exactly(subgroup, matching_subgroup)
          end

          it 'includes the parent of a matching project' do
            matching_project = create(:project, namespace: subgroup, name: 'Testproject', creator: user)

            expect(finder.execute).to contain_exactly(subgroup, matching_project)
          end

          context 'with a small page size' do
            let(:params) { { filter: 'test', per_page: 1 } }

            it 'contains all the ancestors of a matching subgroup regardless the page size' do
              subgroup = create(:group, :private, parent: group)
              matching = create(:group, :private, name: 'testgroup', parent: subgroup)

              expect(finder.execute).to contain_exactly(subgroup, matching)
            end
          end

          it 'does not include the parent itself' do
            group.update!(name: 'test')

            expect(finder.execute).not_to include(group)
          end
        end

        context 'when items more than Kaminari.config.default_per_page' do
          let_it_be(:filter) { 'filtered-group' }
          let_it_be(:per_page) { 2 }
          let_it_be(:params) { { filter: filter } }
          let_it_be(:subgroups) { Array.new(per_page) { create(:group, parent: group) } }
          let_it_be(:sub_subgroups) { subgroups.map { |subgroup| create(:group, parent: subgroup) } }
          let_it_be(:matching_descendants) do
            sub_subgroups.map.with_index do |sub_subgroup, index|
              Array.new(per_page) do |descendant_index|
                formatted_index = "#{index}#{descendant_index}"
                create(:group, :public, parent: sub_subgroup, name: "#{filter}-#{formatted_index}")
              end
            end.flatten
          end

          before do
            allow(Kaminari.config).to receive(:default_per_page).and_return(per_page)
          end

          it 'returns the correct descendants with their ancestors' do
            expect(finder.execute).to contain_exactly(
              subgroups.first,
              sub_subgroups.first,
              *matching_descendants.first(2)
            )
          end
        end
      end
    end
  end
end
