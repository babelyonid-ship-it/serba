# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::DuoEnabledHierarchy, feature_category: :duo_agent_platform do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:root) { create(:group) }
  let_it_be(:group) { create(:group, parent: root) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:child) { create(:group, parent: subgroup) }
  let_it_be(:sibling) { create(:group, parent: root) }
  let_it_be(:group_project) { create(:project, group: group) }
  let_it_be(:child_project) { create(:project, group: child) }

  let(:hierarchy) { described_class.new(group) }
  let(:namespace_ids) { Namespace.where(id: hierarchy.namespace_ids).pluck(:id) }
  let(:project_ids) { Project.where(id: hierarchy.project_ids).pluck(:id) }

  def set_namespace(namespace, enabled, lock: false, admin: false)
    NamespaceSetting.where(namespace_id: namespace.id).update_all(
      duo_features_enabled: enabled, lock_duo_features_enabled: lock || admin, admin_locked_duo_features_enabled: admin
    )
  end

  def set_project(project, enabled)
    project.reset.project_setting.update!(duo_features_enabled: enabled)
  end

  def readers
    [
      [group, subgroup, child].select { |namespace| namespace.reset.namespace_settings.duo_features_enabled }.map(&:id),
      [group_project, child_project].select { |project| project.reset.project_setting.duo_features_enabled }.map(&:id)
    ]
  end

  shared_examples 'matching the setting each record reads' do
    it 'returns the groups and projects that read as enabled', :aggregate_failures do
      enabled_namespace_ids, enabled_project_ids = readers

      expect(namespace_ids).to match_array(enabled_namespace_ids)
      expect(project_ids).to match_array(enabled_project_ids)
    end
  end

  describe 'without locks' do
    where(:group_setting, :subgroup_setting, :instance_setting, :expected_namespaces) do
      true  | nil   | true  | %i[group subgroup child]
      true  | false | true  | %i[group]
      false | nil   | true  | []
      false | true  | true  | %i[subgroup child]
      nil   | nil   | true  | %i[group subgroup child]
      nil   | nil   | false | []
    end

    with_them do
      before do
        set_namespace(root, nil)
        set_namespace(group, group_setting)
        set_namespace(subgroup, subgroup_setting)
        set_namespace(child, nil)
        stub_application_setting(duo_features_enabled: instance_setting)
      end

      it 'resolves NULL settings from the nearest ancestor' do
        expect(namespace_ids).to match_array(expected_namespaces.map { |name| public_send(name).id })
      end

      it_behaves_like 'matching the setting each record reads'
    end

    it 'uses each project\'s own setting' do
      set_project(child_project, false)

      expect(project_ids).to contain_exactly(group_project.id)
    end

    it 'checks for locks once and adds no lock filter', :aggregate_failures do
      recorder = ActiveRecord::QueryRecorder.new do
        hierarchy.project_ids.to_a
        hierarchy.namespace_ids.to_a
      end

      expect(recorder.log.count { |query| query.include?('lock_duo_features_enabled') }).to eq(2)
      expect(recorder.log.join).not_to include('!= ALL')
    end
  end

  describe 'with locks' do
    before do
      set_namespace(child, !locked_value)
      set_project(child_project, !locked_value)
    end

    where(:locked_value) { [true, false] }

    with_them do
      context 'when a subgroup locks the setting' do
        before do
          set_namespace(subgroup, locked_value, lock: true)
        end

        it_behaves_like 'matching the setting each record reads'
      end

      context 'when the group turns the setting off above a subgroup lock' do
        before do
          set_namespace(group, false)
          set_project(group_project, false)
          set_namespace(subgroup, locked_value, lock: true)
        end

        it_behaves_like 'matching the setting each record reads'
      end

      context 'when an ancestor of the group locks the setting' do
        before do
          set_namespace(root, locked_value, lock: true)
        end

        it_behaves_like 'matching the setting each record reads'

        it 'returns the whole hierarchy or nothing without a lock filter', :aggregate_failures do
          recorder = ActiveRecord::QueryRecorder.new do
            expect(namespace_ids.size).to eq(locked_value ? 3 : 0)
            expect(project_ids.size).to eq(locked_value ? 2 : 0)
          end

          expect(recorder.log.join).not_to include('!= ALL', 'shadowing_locks')
        end
      end

      context 'when the group locks the setting' do
        before do
          set_namespace(group, locked_value, lock: true)
        end

        it_behaves_like 'matching the setting each record reads'

        it 'adds no lock filter' do
          recorder = ActiveRecord::QueryRecorder.new do
            namespace_ids
            project_ids
          end

          expect(recorder.log.join).not_to include('effective_locks')
        end
      end

      context 'when a subgroup lock sits below a lock on an ancestor' do
        before do
          set_namespace(subgroup, !locked_value, lock: true)
          set_namespace(root, locked_value, lock: true)
        end

        it_behaves_like 'matching the setting each record reads'

        it 'limits the lock filter to the group' do
          recorder = ActiveRecord::QueryRecorder.new do
            namespace_ids
            project_ids
          end

          expect(recorder.log.join).not_to include('shadowing_locks', '!= ALL')
        end
      end

      context 'when the group lock sits below a lock on an ancestor' do
        before do
          set_namespace(group, !locked_value, lock: true)
          set_namespace(root, locked_value, lock: true)
        end

        it_behaves_like 'matching the setting each record reads'
      end

      context 'when a deeper lock has the opposite value' do
        before do
          set_namespace(child, !locked_value, lock: true)
          set_namespace(subgroup, locked_value, lock: true)
        end

        it_behaves_like 'matching the setting each record reads'
      end

      context 'when a shallower lock has the opposite value' do
        before do
          set_namespace(subgroup, locked_value, lock: true)
          set_namespace(group, !locked_value, lock: true)
        end

        it_behaves_like 'matching the setting each record reads'
      end

      context 'when an admin locks a subgroup below an Owner lock on an ancestor' do
        before do
          set_namespace(root, !locked_value, lock: true)
          set_namespace(subgroup, locked_value, admin: true)
        end

        it_behaves_like 'matching the setting each record reads'
      end

      context 'when an admin locks the group below an Owner lock on an ancestor' do
        before do
          set_namespace(root, !locked_value, lock: true)
          set_namespace(group, locked_value, admin: true)
        end

        it_behaves_like 'matching the setting each record reads'
      end

      context 'when an admin locks an ancestor above an Owner lock on a subgroup' do
        before do
          set_namespace(root, locked_value, admin: true)
          set_namespace(subgroup, !locked_value, lock: true)
        end

        it_behaves_like 'matching the setting each record reads'
      end

      context 'when an admin locks a subgroup below an admin lock on an ancestor' do
        before do
          set_namespace(root, !locked_value, admin: true)
          set_namespace(subgroup, locked_value, admin: true)
        end

        it_behaves_like 'matching the setting each record reads'
      end
    end

    context 'when another branch of the hierarchy locks the setting' do
      let(:locked_value) { true }

      before do
        set_namespace(sibling, false, lock: true)
      end

      it 'does not affect the group' do
        expect(project_ids).to contain_exactly(group_project.id)
      end
    end
  end

  describe 'when the instance locks the setting' do
    before do
      set_project(child_project, false)
      set_namespace(subgroup, false)
      stub_application_setting(lock_duo_features_enabled: true, duo_features_enabled: instance_setting)
    end

    context 'when it turns Duo features off' do
      let(:instance_setting) { false }

      it 'returns nothing', :aggregate_failures do
        expect(namespace_ids).to be_empty
        expect(project_ids).to be_empty
      end
    end

    context 'when it turns Duo features on' do
      let(:instance_setting) { true }

      it 'returns every group and project', :aggregate_failures do
        expect(namespace_ids).to contain_exactly(group.id, subgroup.id, child.id)
        expect(project_ids).to contain_exactly(group_project.id, child_project.id)
      end
    end

    context 'when an admin lock sits below the group' do
      let(:instance_setting) { true }

      before do
        set_namespace(subgroup, false, admin: true)
      end

      it_behaves_like 'matching the setting each record reads'
    end
  end
end
