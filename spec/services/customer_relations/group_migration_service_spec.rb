# frozen_string_literal: true

require 'spec_helper'

RSpec.describe CustomerRelations::GroupMigrationService, feature_category: :service_desk do
  let_it_be(:old_group) { create(:group) }
  let_it_be(:new_group) { create(:group) }
  let(:was_crm_source) { true }
  let(:service) { described_class.new(old_group.id, new_group.id, was_crm_source, old_group.id) }

  let_it_be(:duplicate_organization) { create(:crm_organization, group: old_group, name: "Organization A") }
  let_it_be(:unique_organization) { create(:crm_organization, group: old_group, name: "Organization B") }
  let_it_be(:duplicate_contact) do
    create(:contact, group: old_group, organization: duplicate_organization, email: "duplicate_contact@example.com")
  end

  let_it_be(:unique_contact) do
    create(:contact, group: old_group, organization: unique_organization, email: "unique_contact@example.com")
  end

  let_it_be(:existing_organization) { create(:crm_organization, group: new_group, name: "Organization A") }
  let_it_be(:existing_contact) do
    create(:contact, group: new_group, organization: existing_organization, email: "duplicate_contact@example.com")
  end

  describe '#execute' do
    it "copies unique organizations and contacts to the new group" do
      service.execute

      expect(CustomerRelations::Organization.where(group_id: new_group.id).count).to eq(2)
      expect(CustomerRelations::Organization.where(group_id: new_group.id).pluck(:name))
        .to include("Organization A", "Organization B")

      expect(CustomerRelations::Contact.where(group_id: new_group.id).count).to eq(2)
      expect(CustomerRelations::Contact.where(group_id: new_group.id).pluck(:email))
        .to include("duplicate_contact@example.com", "unique_contact@example.com")
    end

    it 'updates the issues with the contact_ids from the new group' do
      duplicate_issue_contact = create(:issue_customer_relations_contact, :for_contact, contact: duplicate_contact)
      unique_issue_contact = create(:issue_customer_relations_contact, :for_contact, contact: unique_contact)

      service.execute

      expect { duplicate_issue_contact.reload }.to change { duplicate_issue_contact.contact_id }
        .from(duplicate_contact.id).to(existing_contact.id)
      expect { unique_issue_contact.reload }.not_to change { unique_issue_contact.contact.email }
    end

    context 'when another group uses the old group as its contact source' do
      let_it_be(:other_group) { create(:group) }
      let_it_be(:other_issue_contact) do
        create(:crm_settings, group: other_group, source_group: old_group)

        create(:issue_customer_relations_contact,
          contact: duplicate_contact, issue: create(:issue, project: create(:project, group: other_group)))
      end

      it 'does not update issues outside the transferred group' do
        expect { service.execute }.not_to change { other_issue_contact.reload.contact_id }
      end

      it 'keeps the organizations and contacts in the old group' do
        service.execute

        expect(CustomerRelations::Organization.where(group_id: old_group.id).count).to eq(2)
        expect(CustomerRelations::Contact.where(group_id: old_group.id).count).to eq(2)
      end
    end

    context 'when only a subgroup of the contact source users is transferred' do
      let_it_be(:parent_group) { create(:group) }
      let_it_be(:transferred_group) { create(:group, parent: parent_group) }
      let_it_be(:sibling_group) { create(:group, parent: parent_group) }
      let(:was_crm_source) { false }
      let(:service) { described_class.new(old_group.id, new_group.id, was_crm_source, transferred_group.id) }

      before_all do
        create(:crm_settings, group: parent_group, source_group: old_group)
      end

      it 'only updates issues in the transferred group and its descendants' do
        transferred_issue_contact = create(:issue_customer_relations_contact,
          contact: duplicate_contact,
          issue: create(:issue, project: create(:project, group: create(:group, parent: transferred_group))))
        group_level_issue_contact = create(:issue_customer_relations_contact,
          contact: duplicate_contact, issue: create(:work_item, :group_level, namespace: transferred_group))
        sibling_issue_contact = create(:issue_customer_relations_contact,
          contact: duplicate_contact, issue: create(:issue, project: create(:project, group: sibling_group)))

        service.execute

        expect(transferred_issue_contact.reload.contact_id).to eq(existing_contact.id)
        expect(group_level_issue_contact.reload.contact_id).to eq(existing_contact.id)
        expect(sibling_issue_contact.reload.contact_id).to eq(duplicate_contact.id)
      end
    end

    context 'when was_crm_source flag is true' do
      it 'deletes the organizations and contacts from the old group' do
        service.execute

        expect(CustomerRelations::Organization.where(group_id: old_group.id)).to be_empty
        expect(CustomerRelations::Contact.where(group_id: old_group.id)).to be_empty
      end
    end

    context 'when was_crm_source flag is false' do
      let(:was_crm_source) { false }

      it 'leaves the organizations and contacts in the old group' do
        service.execute

        expect(CustomerRelations::Organization.where(group_id: old_group.id).count).to eq(2)
        expect(CustomerRelations::Contact.where(group_id: old_group.id).count).to eq(2)
      end
    end
  end
end
