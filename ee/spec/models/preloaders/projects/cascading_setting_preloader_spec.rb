# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Preloaders::Projects::CascadingSettingPreloader, feature_category: :ai_abstraction_layer do
  context 'with the duo_features_enabled admin lock' do
    let_it_be(:parent) { create(:group) }
    let_it_be(:locked) { create(:group, parent: parent) }
    let_it_be(:child) { create(:group, parent: locked) }
    let_it_be(:project_in_locked) { create(:project, group: locked) }
    let_it_be(:project_in_child) { create(:project, group: child) }

    let(:projects) { Project.id_in([project_in_locked, project_in_child]).order(:id).to_a }

    before do
      NamespaceSetting.where(namespace_id: parent.id)
        .update_all(duo_features_enabled: true, lock_duo_features_enabled: true)
      NamespaceSetting.where(namespace_id: locked.id).update_all(
        duo_features_enabled: false, lock_duo_features_enabled: true, admin_locked_duo_features_enabled: true
      )
    end

    shared_examples 'reads the admin lock' do
      it 'preloads the admin lock for every project', :aggregate_failures do
        described_class.new(projects, :duo_features_enabled).execute

        expect(projects.map { |project| project.project_setting.duo_features_enabled }).to match_array([false, false])
        expect(projects.map { |project| Project.find(project.id).project_setting.duo_features_enabled })
          .to match_array([false, false])
      end
    end

    context 'when an Owner lock sits above the admin lock' do
      it_behaves_like 'reads the admin lock'
    end

    context 'when an Owner lock sits below the admin lock' do
      before do
        NamespaceSetting.where(namespace_id: child.id)
          .update_all(duo_features_enabled: true, lock_duo_features_enabled: true)
      end

      it_behaves_like 'reads the admin lock'
    end

    context 'when only Owner locks exist and a cascaded copy holds NULL' do
      before do
        NamespaceSetting.where(namespace_id: locked.id).update_all(
          duo_features_enabled: nil, lock_duo_features_enabled: true, admin_locked_duo_features_enabled: false
        )
      end

      it 'preloads the root value for every project', :aggregate_failures do
        described_class.new(projects, :duo_features_enabled).execute

        expect(projects.map { |project| project.project_setting.duo_features_enabled }).to match_array([true, true])
        expect(projects.map { |project| Project.find(project.id).project_setting.duo_features_enabled })
          .to match_array([true, true])
      end
    end
  end

  context 'with a setting whose project column can be NULL' do
    let_it_be(:root) { create(:group) }
    let_it_be(:near) { create(:group, parent: root) }
    let_it_be(:far_child) { create(:group, parent: create(:group, parent: root)) }
    let_it_be(:unset_root) { create(:group) }
    let_it_be(:locked_root) { create(:group) }

    let_it_be(:own_value) { create(:project, group: near) }
    let_it_be(:nearest_ancestor) { create(:project, group: near) }
    let_it_be(:farther_ancestor) { create(:project, group: far_child) }
    let_it_be(:no_ancestor_value) { create(:project, group: create(:group, parent: unset_root)) }
    let_it_be(:locked_by_ancestor) { create(:project, group: create(:group, parent: locked_root)) }
    let_it_be(:personal) { create(:project) }

    let(:attribute) { :duo_remote_flows_enabled }
    let(:all) { [own_value, nearest_ancestor, farther_ancestor, no_ancestor_value, locked_by_ancestor, personal] }

    before_all do
      NamespaceSetting.where(namespace_id: root.id).update_all(duo_remote_flows_enabled: false)
      NamespaceSetting.where(namespace_id: near.id).update_all(duo_remote_flows_enabled: true)
      NamespaceSetting.where(namespace_id: locked_root.id)
        .update_all(duo_remote_flows_enabled: false, lock_duo_remote_flows_enabled: true)
      set_own_value(own_value, false)
      set_own_value(locked_by_ancestor, true)
    end

    # @note Skips validation, so the project can hold a value that a locked ancestor overrides.
    def set_own_value(project, value)
      project.project_setting.tap { |setting| setting.duo_remote_flows_enabled = value }.save!(validate: false)
    end

    def fresh(projects)
      Project.id_in(projects.map(&:id)).order(:id).to_a
    end

    def read_values(projects)
      projects.map { |project| project.project_setting.public_send(attribute) }
    end

    def namespace_setting_queries(recorder)
      recorder.log.count { |query| query.include?('"namespace_settings"') }
    end

    shared_examples 'reads the same values as projects that are not preloaded' do |expected|
      it 'matches the values without a preload, with no query on read', :aggregate_failures do
        not_preloaded = read_values(fresh(all))

        projects = fresh(all)
        described_class.new(projects, attribute).execute
        values = nil
        read = ActiveRecord::QueryRecorder.new { values = read_values(projects) }

        expect(values).to eq(not_preloaded)
        expect(values).to eq(expected)
        expect(namespace_setting_queries(read)).to eq(0)
      end
    end

    context 'when the instance does not lock the setting' do
      before do
        stub_application_setting(duo_remote_flows_enabled: true, lock_duo_remote_flows_enabled: false)
      end

      # own value, nearest ancestor, farther ancestor, instance setting, locked ancestor, no group
      it_behaves_like 'reads the same values as projects that are not preloaded',
        [false, true, false, true, false, true]
    end

    context 'when the instance locks the setting' do
      before do
        stub_application_setting(duo_remote_flows_enabled: false, lock_duo_remote_flows_enabled: true)
      end

      it_behaves_like 'reads the same values as projects that are not preloaded', Array.new(6, false)
    end

    it 'runs a fixed number of NamespaceSetting queries for any number of projects' do
      one = ActiveRecord::QueryRecorder.new { described_class.new(fresh([own_value]), attribute).execute }
      many = ActiveRecord::QueryRecorder.new { described_class.new(fresh(all), attribute).execute }

      expect(namespace_setting_queries(one)).to eq(2)
      expect(namespace_setting_queries(many)).to eq(2)
    end

    it 'preloads the values when the attribute is a string' do
      projects = fresh(all)
      described_class.new(projects, attribute.to_s).execute
      read = ActiveRecord::QueryRecorder.new { read_values(projects) }

      expect(namespace_setting_queries(read)).to eq(0)
    end

    it 'does not look up inherited values for a setting whose project column cannot be NULL' do
      recorder = ActiveRecord::QueryRecorder.new { described_class.new(fresh(all), :duo_features_enabled).execute }

      expect(namespace_setting_queries(recorder)).to eq(1)
    end
  end
end
