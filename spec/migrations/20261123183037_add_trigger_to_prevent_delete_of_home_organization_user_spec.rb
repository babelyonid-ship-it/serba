# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe AddTriggerToPreventDeleteOfHomeOrganizationUser, migration: :gitlab_main_org, feature_category: :organization do
  let(:connection) { ApplicationRecord.connection }
  let(:organizations) { table(:organizations) }
  let(:organization_users) { table(:organization_users) }
  let(:users) { table(:users) }

  let!(:home_organization) { organizations.create!(name: 'Home', path: 'home') }
  let!(:other_organization) { organizations.create!(name: 'Other', path: 'other') }
  let!(:third_organization) { organizations.create!(name: 'Third', path: 'third') }
  let!(:user) do
    users.create!(email: 'user@example.com', username: 'user', projects_limit: 10,
      organization_id: home_organization.id)
  end

  let!(:other_user) do
    users.create!(email: 'other@example.com', username: 'other', projects_limit: 10,
      organization_id: other_organization.id)
  end

  let!(:home_organization_user) do
    organization_users.create!(organization_id: home_organization.id, user_id: user.id)
  end

  let!(:other_organization_user) do
    organization_users.create!(organization_id: other_organization.id, user_id: user.id)
  end

  describe '#up' do
    before do
      migrate!
    end

    it 'prevents deleting the home organization membership with raw SQL' do
      expect { connection.execute("DELETE FROM organization_users WHERE id = #{home_organization_user.id}") }
        .to raise_error(ActiveRecord::StatementInvalid, /home Organization membership is not allowed/)
    end

    it 'prevents deleting the home organization membership with delete_all' do
      expect { organization_users.where(id: home_organization_user.id).delete_all }
        .to raise_error(ActiveRecord::StatementInvalid, /home Organization membership is not allowed/)
    end

    it 'prevents deleting the home organization membership with delete' do
      expect { home_organization_user.delete }
        .to raise_error(ActiveRecord::StatementInvalid, /home Organization membership is not allowed/)
    end

    it 'allows deleting a non-home organization membership' do
      expect { organization_users.where(id: other_organization_user.id).delete_all }
        .to change { organization_users.count }.from(2).to(1)
    end

    it 'allows deleting the home organization membership after the home organization changes' do
      user.update!(organization_id: other_organization.id)

      expect { home_organization_user.delete }.to change { organization_users.count }.from(2).to(1)
    end

    it 'allows the memberships to cascade when the user is deleted' do
      expect { user.delete }.to change { organization_users.count }.from(2).to(0)
    end

    it 'prevents moving the home organization membership to another organization' do
      expect { home_organization_user.update!(organization_id: third_organization.id) }
        .to raise_error(ActiveRecord::StatementInvalid, /home Organization membership is not allowed/)
    end

    it 'prevents moving the home organization membership to another user' do
      expect { home_organization_user.update!(user_id: other_user.id) }
        .to raise_error(ActiveRecord::StatementInvalid, /home Organization membership is not allowed/)
    end

    it 'allows updating the home organization membership when its keys are unchanged' do
      expect do
        organization_users.where(id: home_organization_user.id)
          .update_all(organization_id: home_organization.id, user_id: user.id, access_level: 50)
      end.to change { home_organization_user.reload.access_level }.to(50)
    end

    it 'allows moving a non-home organization membership' do
      expect { other_organization_user.update!(organization_id: third_organization.id) }
        .to change { other_organization_user.reload.organization_id }.to(third_organization.id)
    end
  end

  describe '#down' do
    it 'removes the trigger and function', :aggregate_failures do
      migrate!
      schema_migrate_down!

      expect(connection.select_value(
        "SELECT 1 FROM pg_trigger WHERE tgname = '#{described_class::TRIGGER_NAME}'"
      )).to be_nil
      expect(connection.select_value(
        "SELECT 1 FROM pg_proc WHERE proname = '#{described_class::FUNCTION_NAME}'"
      )).to be_nil
      expect { home_organization_user.delete }.to change { organization_users.count }.by(-1)
    end
  end
end
