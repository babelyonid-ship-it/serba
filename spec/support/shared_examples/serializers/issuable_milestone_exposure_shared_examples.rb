# frozen_string_literal: true

# Requires `represent`, a lambda taking (issuable, user) and returning the serialized hash.
RSpec.shared_examples 'exposes the issuable milestone only when readable #security' do |factory, project_attribute|
  let_it_be(:private_group) { create(:group, :private) }
  let_it_be(:group_member) { create(:user, guest_of: private_group) }
  let_it_be(:private_group_milestone) { create(:milestone, group: private_group) }
  let_it_be(:public_project) { create(:project, :public, :repository) }
  let_it_be(:project_milestone) { create(:milestone, project: public_project) }
  let_it_be_with_reload(:issuable) { create(factory, project_attribute => public_project) }

  def serialized_milestone(user)
    represent.call(issuable, user).with_indifferent_access[:milestone]
  end

  context 'when the milestone belongs to a group the user cannot read' do
    before do
      # Simulates a reference left behind by an earlier group transfer
      issuable.update_column(:milestone_id, private_group_milestone.id)
    end

    it 'does not expose the milestone to anonymous users' do
      expect(serialized_milestone(nil)).to be_nil
    end

    it 'exposes the milestone to members of the milestone group' do
      expect(serialized_milestone(group_member)).to include(id: private_group_milestone.id)
    end
  end

  context 'when the milestone is readable' do
    before do
      issuable.update_column(:milestone_id, project_milestone.id)
    end

    it 'exposes the milestone to anonymous users' do
      expect(serialized_milestone(nil)).to include(id: project_milestone.id)
    end
  end
end
