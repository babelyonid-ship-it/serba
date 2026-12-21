# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe DropSyncWorkItemPositionsFromIssuesTrigger, feature_category: :team_planning do
  let(:organization) { table(:organizations).create!(name: 'organization', path: 'organization') }
  let(:group) do
    table(:namespaces).create!(name: 'group', path: 'group', type: 'Group', organization_id: organization.id)
  end

  let(:project_namespace) do
    table(:namespaces).create!(
      name: 'project', path: 'project', type: 'Project', parent_id: group.id, organization_id: organization.id
    ).tap { |namespace| namespace.update!(traversal_ids: [group.id, namespace.id]) }
  end

  let(:project) do
    table(:projects).create!(
      namespace_id: group.id, project_namespace_id: project_namespace.id, organization_id: organization.id
    )
  end

  let(:positions) { table(:work_item_positions) }

  def create_issue(relative_position)
    table(:issues).create!(
      project_id: project.id, namespace_id: project_namespace.id, work_item_type_id: 1,
      title: 'issue', relative_position: relative_position
    )
  end

  before do
    group.update!(traversal_ids: [group.id])
  end

  it 'stops syncing issue positions to work_item_positions' do
    reversible_migration do |migration|
      migration.before -> {
        issue = create_issue(100)

        expect(positions.find_by(work_item_id: issue.id)).to have_attributes(
          relative_position: 100, relative_positioning_namespace_id: group.id
        )
      }

      migration.after -> {
        issue = create_issue(100)

        expect(positions.find_by(work_item_id: issue.id)).to be_nil
      }
    end
  end
end
