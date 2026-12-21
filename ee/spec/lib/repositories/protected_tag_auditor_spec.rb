# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Repositories::ProtectedTagAuditor, feature_category: :source_code_management do
  let_it_be_with_reload(:project) { create(:project) }
  let_it_be(:author) { create(:user) }
  let_it_be(:member) { create(:user, developer_of: project) }

  let(:protected_tag) { create(:protected_tag, project: project, name: 'v*') }
  let(:maintainers) { protected_tag.create_access_levels.find { |level| level.user_id.nil? } }

  subject(:auditor) { described_class.new(author, protected_tag) }

  before do
    stub_licensed_features(
      admin_audit_log: true, audit_events: true, extended_audit_events: true, protected_refs_for_users: true
    )
  end

  describe '.snapshot' do
    it 'describes the protected tag and who is allowed to create it', :aggregate_failures do
      protected_tag.create_access_levels.create!(user: member)

      snapshot = described_class.snapshot(protected_tag)

      expect(snapshot.name).to eq('v*')
      expect(snapshot.create_access_levels).to contain_exactly('Maintainers', member.name)
      expect(snapshot.create_access_level_grants.pluck(:user_id)).to contain_exactly(nil, member.id)
    end

    context 'when a private group the author cannot read is allowed to create #security' do
      let_it_be(:private_group) { create(:group, :private) }

      before do
        create(:project_group_link, project: project, group: private_group, group_access: Gitlab::Access::DEVELOPER)
        protected_tag.create_access_levels.create!(group: private_group)
      end

      it 'keeps the real group name', :aggregate_failures do
        expect(Ability.allowed?(author, :read_group, private_group)).to be(false)
        expect(described_class.snapshot(protected_tag).create_access_levels)
          .to contain_exactly('Maintainers', private_group.name)
      end
    end

    context 'when a deploy key the author cannot read is allowed to create #security' do
      let_it_be(:key_owner) { create(:user, maintainer_of: project) }
      let_it_be(:deploy_key) do
        create(:deploy_keys_project, :write_access, project: project, deploy_key: create(:deploy_key, user: key_owner))
          .deploy_key
      end

      before do
        protected_tag.create_access_levels.create!(deploy_key: deploy_key)
      end

      it 'keeps the real deploy key title', :aggregate_failures do
        expect(Ability.allowed?(author, :read_deploy_key, deploy_key)).to be(false)
        expect(described_class.snapshot(protected_tag).create_access_levels)
          .to contain_exactly('Maintainers', deploy_key.title)
      end
    end
  end

  describe '#audit_enabled?' do
    it { expect(auditor.audit_enabled?).to be(true) }

    context 'when audit events are not licensed' do
      before do
        stub_licensed_features(admin_audit_log: false, audit_events: false, extended_audit_events: false)
      end

      it { expect(auditor.audit_enabled?).to be(false) }
    end
  end

  describe '#created' do
    it 'audits the protected tag with who is allowed to create it', :aggregate_failures do
      expect { auditor.created }.to change { AuditEventReader.count }.by(1)

      expect(AuditEventReader.last).to have_attributes(
        author_id: author.id, project_id: project.id, target_id: protected_tag.id, target_type: 'ProtectedTag'
      )
      expect(AuditEventReader.last.details).to include(
        event_name: 'protected_tag_created',
        target_details: 'v*',
        custom_message: 'Added protected tag with [allowed to create: ["Maintainers"]]',
        create_access_levels: ['Maintainers']
      )
    end
  end

  describe '#updated' do
    let!(:previous) { described_class.snapshot(protected_tag) }

    context 'when a role is changed' do
      before do
        maintainers.update!(access_level: Gitlab::Access::DEVELOPER)
      end

      it 'audits the previous and new access levels', :aggregate_failures do
        expect { auditor.updated(previous) }.to change { AuditEventReader.count }.by(1)

        expect(AuditEventReader.last).to have_attributes(
          author_id: author.id, project_id: project.id, target_id: protected_tag.id, target_type: 'ProtectedTag'
        )
        expect(AuditEventReader.last.details).to include(
          event_name: 'protected_tag_updated',
          target_details: 'v*',
          custom_message: 'Changed allowed to create from ["Maintainers"] to ["Developers + Maintainers"]',
          change: 'allowed to create',
          from: ['Maintainers'],
          to: ['Developers + Maintainers']
        )
      end
    end

    context 'when a user is added' do
      before do
        protected_tag.create_access_levels.create!(user: member)
      end

      it 'audits the user by name', :aggregate_failures do
        expect { auditor.updated(previous) }.to change { AuditEventReader.count }.by(1)

        expect(AuditEventReader.last.details).to include(
          change: 'allowed to create',
          from: ['Maintainers'],
          to: contain_exactly('Maintainers', member.name)
        )
      end
    end

    context 'when a user is replaced by another user with the same name' do
      let_it_be(:namesake) { create(:user, name: member.name, developer_of: project) }

      let(:protected_tag) { create(:protected_tag, project: project, name: 'v*', authorize_user_to_create: member) }

      before do
        protected_tag.create_access_levels.find { |level| level.user_id == member.id }.update!(user: namesake)
      end

      it 'audits the change' do
        expect { auditor.updated(previous) }.to change { AuditEventReader.count }.by(1)
      end
    end

    context 'when the name is changed' do
      before do
        protected_tag.update!(name: 'release-*')
      end

      it 'audits the previous and new name', :aggregate_failures do
        expect { auditor.updated(previous) }.to change { AuditEventReader.count }.by(1)

        expect(AuditEventReader.last.details).to include(
          event_name: 'protected_tag_updated',
          target_details: 'release-*',
          custom_message: 'Changed name from v* to release-*',
          change: 'name',
          from: 'v*',
          to: 'release-*'
        )
      end
    end

    context 'when the name and who is allowed to create are changed' do
      before do
        protected_tag.update!(name: 'release-*')
        maintainers.update!(access_level: Gitlab::Access::DEVELOPER)
      end

      it 'audits each change', :aggregate_failures do
        expect { auditor.updated(previous) }.to change { AuditEventReader.count }.by(2)

        expect(AuditEventReader.last(2).map { |event| event.details[:change] })
          .to contain_exactly('name', 'allowed to create')
      end
    end

    context 'when nothing is changed' do
      it 'does not audit' do
        expect { auditor.updated(previous) }.not_to change { AuditEventReader.count }
      end
    end
  end

  describe '#removed' do
    it 'audits the removal with who was allowed to create the tag', :aggregate_failures do
      previous = described_class.snapshot(protected_tag)
      protected_tag.destroy!

      expect { auditor.removed(previous) }.to change { AuditEventReader.count }.by(1)

      expect(AuditEventReader.last).to have_attributes(
        author_id: author.id, project_id: project.id, target_id: protected_tag.id, target_type: 'ProtectedTag'
      )
      expect(AuditEventReader.last.details).to include(
        event_name: 'protected_tag_removed',
        target_details: 'v*',
        custom_message: 'Unprotected tag',
        create_access_levels: ['Maintainers']
      )
    end
  end

  context 'when audit events are not licensed' do
    before do
      stub_licensed_features(admin_audit_log: false, audit_events: false, extended_audit_events: false)
    end

    it 'does not audit' do
      expect { auditor.created }.not_to change { AuditEventReader.count }
    end
  end
end
