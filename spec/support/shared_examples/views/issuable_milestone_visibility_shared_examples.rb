# frozen_string_literal: true

# Requires `render_for`, a lambda taking (issuable, user) and returning the rendered output.
RSpec.shared_examples 'renders the issuable milestone only when readable #security' do |factory, project_attribute|
  let_it_be(:private_group) { create(:group, :private) }
  let_it_be(:group_member) { create(:user, guest_of: private_group) }
  let_it_be(:private_group_milestone) { create(:milestone, group: private_group, title: 'Private group milestone') }
  let_it_be(:public_project) { create(:project, :public, :repository) }
  let_it_be(:project_milestone) { create(:milestone, project: public_project, title: 'Public project milestone') }
  let_it_be_with_reload(:issuable) { create(factory, project_attribute => public_project) }

  context 'when the milestone belongs to a group the user cannot read' do
    before do
      # Simulates a reference left behind by an earlier group transfer
      issuable.update_column(:milestone_id, private_group_milestone.id)
    end

    it 'does not render the milestone for anonymous users' do
      expect(render_for.call(issuable, nil)).not_to include(private_group_milestone.title)
    end

    it 'renders the milestone for members of the milestone group' do
      expect(render_for.call(issuable, group_member)).to include(private_group_milestone.title)
    end
  end

  context 'when the milestone is readable' do
    before do
      issuable.update_column(:milestone_id, project_milestone.id)
    end

    it 'renders the milestone for anonymous users' do
      expect(render_for.call(issuable, nil)).to include(project_milestone.title)
    end
  end
end
