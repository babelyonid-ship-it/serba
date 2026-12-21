# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Namespaces::ClearMovedDuoTemplateProjectsService, feature_category: :dap_code_review do
  let_it_be(:group) { create(:group) }
  let_it_be(:other_group) { create(:group) }
  let_it_be(:inside_template) { create(:project, group: group) }
  let_it_be(:moved_template) { create(:project, group: other_group) }

  let!(:valid_setting) do
    create(:namespace_template_setting, namespace: group, duo_template_project: inside_template)
  end

  let!(:moved_setting) do
    create(:namespace_template_setting, namespace: create(:group), duo_template_project: moved_template)
  end

  def execute(settings = Namespaces::TemplateSetting.all)
    described_class.new(settings).execute
  end

  def save_template_after_loading(namespace_id, template)
    allow_next_found_instance_of(Namespaces::TemplateSetting) do |setting|
      allow(setting).to receive(:checked_duo_template_project).and_wrap_original do |method|
        Namespaces::TemplateSetting.with_namespace_ids(namespace_id).update_all(duo_template_project_id: template.id)
        method.call
      end
    end
  end

  it 'clears only the template projects outside their namespace', :aggregate_failures do
    execute

    expect(valid_setting.reload.duo_template_project).to eq(inside_template)
    expect(moved_setting.reload.duo_template_project).to be_nil
  end

  it 'logs each cleared template project' do
    expect(Gitlab::AppJsonLogger).to receive(:info).with(
      Labkit::Fields::CLASS_NAME => described_class.name,
      message: 'Cleared a Duo template project that moved out of its namespace',
      event: 'duo_template_project_cleared',
      Labkit::Fields::GL_NAMESPACE_ID => moved_setting.namespace_id,
      Labkit::Fields::GL_PROJECT_ID => moved_template.id
    ).once

    execute
  end

  it 'does not log when the transaction rolls back', :aggregate_failures do
    expect(Gitlab::AppJsonLogger).not_to receive(:info)

    Namespaces::TemplateSetting.transaction do
      execute
      raise ActiveRecord::Rollback
    end

    expect(moved_setting.reload.duo_template_project).to eq(moved_template)
  end

  it 'clears only the settings in the scope' do
    execute(Namespaces::TemplateSetting.with_namespace_ids(group.id))

    expect(moved_setting.reload.duo_template_project).to eq(moved_template)
  end

  it 'filters by template project' do
    execute(Namespaces::TemplateSetting.with_duo_template_project_ids(inside_template.id))

    expect(moved_setting.reload.duo_template_project).to eq(moved_template)
  end

  it 'keeps a template project saved after the settings were loaded', :aggregate_failures do
    saved_template = create(:project, group: moved_setting.namespace)
    save_template_after_loading(moved_setting.namespace_id, saved_template)

    expect(Gitlab::AppJsonLogger).not_to receive(:info)

    execute(Namespaces::TemplateSetting.with_namespace_ids(moved_setting.namespace_id))

    expect(moved_setting.reload.duo_template_project).to eq(saved_template)
  end

  it 'keeps a template project saved after loading when another stale setting uses it', :aggregate_failures do
    saved_template = create(:project, group: moved_setting.namespace)
    other_stale = create(:namespace_template_setting, namespace: create(:group), duo_template_project: saved_template)
    save_template_after_loading(moved_setting.namespace_id, saved_template)

    expect(Gitlab::AppJsonLogger).to receive(:info).with(
      hash_including(Labkit::Fields::GL_NAMESPACE_ID => other_stale.namespace_id)
    ).once

    execute(Namespaces::TemplateSetting.with_namespace_ids([moved_setting.namespace_id, other_stale.namespace_id]))

    expect(moved_setting.reload.duo_template_project).to eq(saved_template)
    expect(other_stale.reload.duo_template_project).to be_nil
  end
end
