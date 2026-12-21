# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Groups::TransferService, :sidekiq_inline, feature_category: :groups_and_projects do
  let_it_be_with_reload(:user) { create(:user) }
  let_it_be_with_reload(:new_parent_group) { create(:group, :public, owners: user) }

  let(:transfer_service) { described_class.new(group, user) }

  describe '#execute' do
    context 'when handling crm' do
      let(:root_group) { create(:group, :public) }
      let(:subgroup) { create(:group, :public, parent: root_group) }
      let(:another_subgroup) { create(:group, :public, parent: root_group) }
      let(:subsubgroup) { create(:group, :public, parent: subgroup) }

      let(:root_project) { create(:project, group: root_group) }
      let(:sub_project) { create(:project, group: subgroup) }
      let(:another_project) { create(:project, group: another_subgroup) }
      let(:subsub_project) { create(:project, group: subsubgroup) }

      let!(:contacts) { create_list(:contact, 4, group: root_group) }
      let!(:crm_organizations) { create_list(:crm_organization, 2, group: root_group) }

      before do
        create(:issue_customer_relations_contact, contact: contacts[0], issue: create(:issue, project: root_project))
        create(:issue_customer_relations_contact, contact: contacts[1], issue: create(:issue, project: sub_project))
        create(:issue_customer_relations_contact, contact: contacts[2], issue: create(:issue, project: another_project))
        create(:issue_customer_relations_contact, contact: contacts[3], issue: create(:issue, project: subsub_project))
        root_group.add_owner(user)
      end

      context 'when moving up' do
        let(:group) { subsubgroup }

        it 'retains issue contacts' do
          expect { transfer_service.execute(root_group) }
            .not_to change { CustomerRelations::IssueContact.count }
        end

        it_behaves_like 'publishes a GroupTransferedEvent' do
          let(:target) { root_group }
        end
      end

      context 'when moving down' do
        let(:group) { subgroup }

        it 'retains issue contacts' do
          expect { transfer_service.execute(another_subgroup) }
          .not_to change { CustomerRelations::IssueContact.count }
        end

        it_behaves_like 'publishes a GroupTransferedEvent' do
          let(:target) { another_subgroup }
        end
      end

      context 'when moving sideways' do
        let(:group) { subsubgroup }

        it 'retains issue contacts' do
          expect { transfer_service.execute(another_subgroup) }
          .not_to change { CustomerRelations::IssueContact.count }
        end

        it_behaves_like 'publishes a GroupTransferedEvent' do
          let(:target) { another_subgroup }
        end
      end

      context 'when moving to a new root group' do
        let(:group) { root_group }

        it 'moves all crm objects' do
          expect { transfer_service.execute(new_parent_group) }
            .to change { root_group.contacts.count }.by(-4)
            .and change { root_group.crm_organizations.count }.by(-2)
        end

        it 'retains issue contacts' do
          expect { transfer_service.execute(new_parent_group) }
            .not_to change { CustomerRelations::IssueContact.count }
        end

        it_behaves_like 'publishes a GroupTransferedEvent' do
          let(:target) { new_parent_group }
        end
      end

      context 'when moving to a subgroup within a new root group' do
        let(:group) { root_group }
        let(:subgroup_in_new_parent_group) { create(:group, parent: new_parent_group) }

        context 'with permission on the root group' do
          it 'moves all crm objects' do
            expect { transfer_service.execute(subgroup_in_new_parent_group) }
              .to change { root_group.contacts.count }.by(-4)
              .and change { root_group.crm_organizations.count }.by(-2)
          end

          it 'retains issue contacts' do
            expect { transfer_service.execute(subgroup_in_new_parent_group) }
              .not_to change { CustomerRelations::IssueContact.count }
          end

          it_behaves_like 'publishes a GroupTransferedEvent' do
            let(:target) { subgroup_in_new_parent_group }
          end

          context 'when only create_crm_organization is denied on the new root group (wrong-permission guard)' do
            before do
              stub_ability(user, new_parent_group, create_crm_organization: false)
            end

            it 'raises error and moves no crm objects', :aggregate_failures do
              expect { transfer_service.execute(subgroup_in_new_parent_group) }
                .not_to change { root_group.crm_organizations.count }

              expect(transfer_service.error).to eq(
                "Group contains contacts/organizations and you don't have enough " \
                  "permissions to move them to the new root group."
              )
            end
          end
        end

        context 'with permission on the subgroup' do
          let(:new_parent_group) { create(:group, :public) }

          before do
            subgroup_in_new_parent_group.add_owner(user)
          end

          it 'raises error' do
            transfer_service.execute(subgroup_in_new_parent_group)

            expect(transfer_service.error).to eq(
              "Group contains contacts/organizations and you don't have enough " \
                "permissions to move them to the new root group."
            )
          end

          it 'does not publish a GroupTransferedEvent' do
            expect { transfer_service.execute(subgroup_in_new_parent_group) }
              .not_to publish_event(Groups::GroupTransferedEvent)
          end

          context 'when the group only has organizations' do
            before do
              CustomerRelations::IssueContact.delete_all
              root_group.contacts.delete_all
            end

            it 'raises error' do
              transfer_service.execute(subgroup_in_new_parent_group)

              expect(transfer_service.error).to eq(
                "Group contains contacts/organizations and you don't have enough " \
                  "permissions to move them to the new root group."
              )
            end
          end

          context 'when the group uses the CRM of another group' do
            before do
              create(:crm_settings, group: root_group, source_group: create(:group))
              root_group.reload
            end

            it 'does not check permissions to move crm objects' do
              transfer_service.execute(subgroup_in_new_parent_group)

              expect(transfer_service.error).to be_nil
            end
          end
        end
      end

      context 'when the group inherits a contact source used by other groups' do
        let_it_be(:shared_source) { create(:group) }
        let_it_be(:shared_contact) { create(:contact, group: shared_source) }
        let_it_be(:other_group) { create(:group) }
        let_it_be(:parent_group) { create(:group, owners: user) }
        let_it_be_with_reload(:group) { create(:group, parent: parent_group) }
        let_it_be(:other_issue_contact) do
          create(:crm_settings, group: other_group, source_group: shared_source)
          create(:crm_settings, group: parent_group, source_group: shared_source)

          create(:issue_customer_relations_contact,
            contact: shared_contact, issue: create(:issue, project: create(:project, group: other_group)))
        end

        let_it_be(:issue_contact) do
          create(:issue_customer_relations_contact,
            contact: shared_contact, issue: create(:issue, project: create(:project, group: group)))
        end

        context 'when the user can read contacts in the source group' do
          before_all do
            shared_source.add_reporter(user)
          end

          it 'only moves the issue contacts of the transferred group' do
            sibling_issue_contact = create(:issue_customer_relations_contact,
              contact: shared_contact,
              issue: create(:issue, project: create(:project, group: create(:group, parent: parent_group))))

            transfer_service.execute(new_parent_group)

            expect(transfer_service.error).to be_nil
            expect(issue_contact.reload.contact.group).to eq(new_parent_group)
            expect(other_issue_contact.reload.contact).to eq(shared_contact)
            expect(sibling_issue_contact.reload.contact).to eq(shared_contact)
          end
        end

        context 'when the user cannot read contacts in the source group' do
          it 'raises error and does not copy the contacts' do
            expect { transfer_service.execute(new_parent_group) }
              .not_to change { new_parent_group.contacts.count }

            expect(transfer_service.error).to eq(
              "Group contains contacts/organizations and you don't have enough " \
                "permissions to move them to the new root group."
            )
          end

          context 'when the source group only has organizations' do
            before do
              CustomerRelations::IssueContact.delete_all
              shared_source.contacts.delete_all
              create(:crm_organization, group: shared_source)
            end

            it 'raises error and does not copy the organizations' do
              expect { transfer_service.execute(new_parent_group) }
                .not_to change { new_parent_group.crm_organizations.count }

              expect(transfer_service.error).to eq(
                "Group contains contacts/organizations and you don't have enough " \
                  "permissions to move them to the new root group."
              )
            end
          end
        end

        context 'when the new parent group uses a contact source the user cannot add contacts to' do
          let_it_be(:other_source) { create(:group) }
          let_it_be(:destination) { create(:group, owners: user) }

          before_all do
            shared_source.add_reporter(user)
            other_source.add_reporter(user)
            create(:crm_settings, group: destination, source_group: other_source)
          end

          it 'raises error and does not copy the contacts' do
            expect { transfer_service.execute(destination) }
              .not_to change { other_source.contacts.count }

            expect(transfer_service.error).to eq(
              "Group contains contacts/organizations and you don't have enough " \
                "permissions to move them to the new root group."
            )
          end

          context 'when the source group only has organizations' do
            before do
              CustomerRelations::IssueContact.delete_all
              shared_source.contacts.delete_all
              create(:crm_organization, group: shared_source)
            end

            it 'raises error and does not copy the organizations' do
              expect { transfer_service.execute(destination) }
                .not_to change { other_source.crm_organizations.count }

              expect(transfer_service.error).to eq(
                "Group contains contacts/organizations and you don't have enough " \
                  "permissions to move them to the new root group."
              )
            end
          end
        end
      end
    end
  end
end
