# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Members::CreatorService, feature_category: :groups_and_projects do
  describe '.add_member' do
    let_it_be_with_reload(:user) { create(:user) }

    context 'when user is a security_policy_bot' do
      let_it_be(:user) { create(:user, :security_policy_bot) }
      let_it_be(:project) { create(:project) }

      subject { described_class.add_member(project, user, :guest) }

      it 'adds a member' do
        expect { subject }.to change { Member.count }.by(1)
      end

      context 'when the user is already a member of another project' do
        let_it_be(:other_project) { create(:project) }
        let_it_be(:membership) { create(:project_member, :guest, source: other_project, user: user) }

        it 'does not add a member' do
          expect { subject }.not_to change { Member.count }
        end

        it 'adds an error message to the member' do
          expect(subject.errors.messages).to include(
            base: ['security policy bot users cannot be added to other projects']
          )
        end
      end
    end

    context 'when assigning a member role' do
      let_it_be(:group) { create(:group) }
      let_it_be(:member_role) { create(:member_role, :guest, namespace: group) }

      subject(:add_member) do
        described_class.add_member(group, user, :guest, member_role_id: member_role.id)
      end

      context 'with custom_roles feature' do
        before do
          stub_licensed_features(custom_roles: true)
        end

        it 'adds a user to members with custom role assigned' do
          expect { add_member }.to change { group.members.count }.by(1)

          member = Member.last

          expect(member.member_role).to eq(member_role)
          expect(member.access_level).to eq(Member::GUEST)
        end
      end

      context 'without custom_roles feature' do
        before do
          stub_licensed_features(custom_roles: false)
        end

        it 'adds a user to members without custom role assigned' do
          expect { add_member }.to change { group.members.count }.by(1)

          member = Member.last

          expect(member.member_role).to be_nil
          expect(member.access_level).to eq(Member::GUEST)
        end
      end
    end

    context 'when inviting or promoting a member to a billable role' do
      let_it_be(:license) { create(:license, plan: License::ULTIMATE_PLAN) }
      let(:access_level) { :developer }
      let(:source) { create(:group) }
      let(:actor) { nil }

      before do
        stub_application_setting(enable_member_promotion_management: true)
        allow(License).to receive(:current).and_return(license)
      end

      subject(:add_member) do
        described_class.add_member(source, user, access_level, current_user: actor)
      end

      context 'with no actor' do
        it 'adds the member' do
          expect { add_member }.to change { Member.count }.by(1)
        end
      end
    end

    context 'when clearing MCP namespace access cache', :use_clean_rails_redis_caching do
      let_it_be(:owner) { create(:user) }
      let_it_be(:group) { create(:group, :public, owners: owner) }

      let(:cache_keys) do
        %w[group_with_mcp_server_enabled root_group_ids].map { |key| ['users', user.id, key] }
      end

      before do
        stub_saas_features(mcp_server_saas_only: true)
      end

      def cache_stale_access(value)
        cache_keys.each { |key| Rails.cache.write(key, value) }
      end

      it 'clears both cache keys for a new projectless-group membership', :aggregate_failures do
        cache_stale_access(false)

        member = Members::Groups::CreatorService.add_member(group, user, :developer, current_user: owner)

        expect(group.projects).to be_empty
        expect(member).to be_persisted
        expect(member.errors).to be_empty
        expect(cache_keys.map { |key| Rails.cache.exist?(key) }).to match_array([false, false])
      end

      it 'preserves both keys when the SaaS feature is unavailable', :aggregate_failures do
        stub_saas_features(mcp_server_saas_only: false)
        cache_stale_access(false)

        member = Members::Groups::CreatorService.add_member(group, user, :developer, current_user: owner)

        expect(member).to be_persisted
        expect(member.errors).to be_empty
        expect(cache_keys.map { |key| Rails.cache.exist?(key) }).to match_array([true, true])
      end

      it 'preserves both keys when membership creation fails', :aggregate_failures do
        cache_stale_access(false)

        member = Members::Groups::CreatorService.add_member(group, user, :developer, current_user: user)

        expect(member).not_to be_persisted
        expect(member.errors).not_to be_empty
        expect(cache_keys.map { |key| Rails.cache.exist?(key) }).to match_array([true, true])
      end

      it 'preserves both keys for an ordinary role update', :aggregate_failures do
        create(:group_member, group: group, user: user, access_level: Gitlab::Access::DEVELOPER)
        cache_stale_access(true)

        member = Members::Groups::CreatorService.add_member(group, user, :maintainer, current_user: owner)

        expect(member.reload.access_level).to eq(Gitlab::Access::MAINTAINER)
        expect(member.errors).to be_empty
        expect(cache_keys.map { |key| Rails.cache.exist?(key) }).to match_array([true, true])
      end

      it 'preserves both keys when the outer transaction rolls back', :aggregate_failures do
        cache_stale_access(false)

        Member.transaction do
          Members::Groups::CreatorService.add_member(group, user, :developer, current_user: owner)
          raise ActiveRecord::Rollback
        end

        expect(group.members.find_by(user_id: user.id)).to be_nil
        expect(cache_keys.map { |key| Rails.cache.exist?(key) }).to match_array([true, true])
      end
    end
  end
end
