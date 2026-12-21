# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Organizations::LinkedGroupMember, feature_category: :organization do
  let_it_be(:default_organization) { create(:organization, :default) } # rubocop:disable Gitlab/RSpec/AvoidCreateDefaultOrganization -- linked groups come from the default organization
  let_it_be(:organization) { create(:organization) }
  let_it_be(:linked_group) { create(:group, organization: default_organization) }
  let_it_be(:subgroup) { create(:group, parent: linked_group) }
  let_it_be(:project) { create(:project, group: subgroup) }
  let_it_be_with_reload(:user) { create(:user) }

  before_all do
    create(:organization_linked_group, organization: organization, group: linked_group)
  end

  def organization_user?(organization, user)
    Organizations::OrganizationUser.exists?(organization: organization, user: user)
  end

  shared_examples 'adds the user to the linking organization' do
    it 'adds the user to the linking organization and to their own' do
      add_member

      expect(organization_user?(organization, user)).to be(true)
      expect(organization_user?(source.organization, user)).to be(true)
    end

    it 'gives the user default access' do
      add_member

      expect(Organizations::OrganizationUser.find_by(organization: organization, user: user)).to be_default
    end
  end

  context 'when the member joins the linked group' do
    let(:source) { linked_group }

    subject(:add_member) { linked_group.add_developer(user) }

    it_behaves_like 'adds the user to the linking organization'

    it 'keeps the access level of an existing organization owner' do
      create(:organization_user, :owner, organization: organization, user: user)

      add_member

      expect(Organizations::OrganizationUser.find_by(organization: organization, user: user)).to be_owner
    end

    it 'rolls back the member when the organization user write fails' do
      allow(Organizations::OrganizationUser).to receive(:create_organization_record_for).and_call_original
      allow(Organizations::OrganizationUser).to receive(:create_organization_record_for)
        .with(user.id, organization.id).and_raise(ActiveRecord::StatementTimeout)

      expect { add_member }.to raise_error(ActiveRecord::StatementTimeout)
      expect(linked_group.members.where(user: user)).to be_empty
    end

    context 'when the organization flag is disabled' do
      before do
        stub_organization_release(org_linked_group: false)
      end

      it 'adds the user to their own organization only' do
        add_member

        expect(organization_user?(organization, user)).to be(false)
        expect(organization_user?(source.organization, user)).to be(true)
      end
    end
  end

  context 'when the member joins a subgroup of the linked group' do
    let(:source) { subgroup }

    subject(:add_member) { subgroup.add_developer(user) }

    it_behaves_like 'adds the user to the linking organization'

    it 'gives an owner of the subgroup default access' do
      subgroup.add_owner(user)

      expect(Organizations::OrganizationUser.find_by(organization: organization, user: user)).to be_default
    end
  end

  context 'when the member owns the linked group' do
    before do
      allow(Authz::Organizations::OwnerRoleSync).to receive(:enabled?).and_return(true)
    end

    def linking_organization_user(user)
      Organizations::OrganizationUser.find_by(organization: organization, user: user)
    end

    it 'gives a new owner default access without the role grant' do
      expect(Authz::Organizations::GrantOwnerRoleWorker).not_to receive(:perform_async)

      linked_group.add_owner(user)

      expect(linking_organization_user(user)).to be_default
    end

    it 'gives a member promoted to owner default access without the role grant' do
      member = linked_group.add_developer(user)

      expect(Authz::Organizations::GrantOwnerRoleWorker).not_to receive(:perform_async)

      member.update!(access_level: Gitlab::Access::OWNER)

      expect(linking_organization_user(user)).to be_default
    end

    it 'keeps default access for an existing user of the linking organization added as owner' do
      create(:organization_user, organization: organization, user: user)

      expect(Authz::Organizations::GrantOwnerRoleWorker).not_to receive(:perform_async)

      linked_group.add_owner(user)

      expect(linking_organization_user(user)).to be_default
    end

    it 'keeps the access level of an existing organization owner' do
      create(:organization_user, :owner, organization: organization, user: user)

      linked_group.add_owner(user)

      expect(linking_organization_user(user)).to be_owner
    end

    it 'keeps the organization owner when the user is demoted' do
      create(:organization_user, :owner, organization: organization, user: user)
      member = linked_group.add_owner(user)

      member.update!(access_level: Gitlab::Access::DEVELOPER)

      expect(linking_organization_user(user)).to be_owner
    end
  end

  context 'when the member joins a project of the linked group' do
    let(:source) { project }

    subject(:add_member) { project.add_developer(user) }

    it_behaves_like 'adds the user to the linking organization'
  end

  context 'when the member is invited' do
    it 'adds the user once they accept the invite' do
      member = create(:group_member, :invited, source: linked_group)

      expect(organization_user?(organization, user)).to be(false)

      member.accept_invite!(user)

      expect(organization_user?(organization, user)).to be(true)
    end
  end

  context 'when the member requests access' do
    it 'adds the user once the request is approved' do
      member = create(:group_member, :access_request, source: linked_group, user: user)

      expect(organization_user?(organization, user)).to be(false)

      member.accept_request(create(:user))

      expect(organization_user?(organization, user)).to be(true)
    end
  end

  context 'when no organization links the group' do
    it 'adds the user to their own organization only' do
      group = create(:group)

      group.add_developer(user)

      expect(organization_user?(organization, user)).to be(false)
      expect(organization_user?(group.organization, user)).to be(true)
    end
  end

  context 'when the linked group already belongs to the linking organization' do
    it 'writes the organization user once' do
      group = create(:group)
      build(:organization_linked_group, organization: group.organization, group: group).save!(validate: false)

      expect(Organizations::OrganizationUser).to receive(:create_organization_record_for).once.and_call_original

      group.add_developer(user)
    end
  end

  context 'when many members join in one request', :request_store do
    it 'looks the link up once' do
      users = create_list(:user, 2)

      expect(Organizations::LinkedGroup).to receive(:organization_id_linked_to).once.and_call_original

      linked_group.add_members(users, :developer)

      expect(users).to all(satisfy { |u| organization_user?(organization, u) })
    end
  end
end
