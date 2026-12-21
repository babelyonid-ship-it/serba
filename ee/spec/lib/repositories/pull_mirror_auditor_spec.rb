# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Repositories::PullMirrorAuditor, feature_category: :repository_services do
  let_it_be(:user) { create(:user) }
  let_it_be(:other_user) { create(:user) }

  def expect_audit(name, message, additional_details)
    expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
      {
        name: name,
        author: user,
        scope: project,
        target: project,
        target_details: project.full_path,
        message: message,
        additional_details: additional_details
      }
    )
  end

  def expect_update_audit(message, additional_details)
    expect_audit('pull_mirror_updated', message, additional_details)
  end

  describe '#execute' do
    context 'when the project is not a pull mirror' do
      let_it_be_with_reload(:project) { create(:project) }

      context 'when pull mirroring is enabled' do
        it 'audits the configuration with the safe URL' do
          auditor = described_class.new(user, project)

          project.update!(
            mirror: true,
            mirror_user_id: user.id,
            import_url: 'https://mirror-user:mirror-secret@example.com/group/project.git',
            mirror_trigger_builds: true
          )

          expect_audit(
            'pull_mirror_created',
            'Created pull mirror from https://*****:*****@example.com/group/project.git',
            {
              url: 'https://*****:*****@example.com/group/project.git',
              mirror_user_id: user.id,
              auth_method: 'password',
              only_mirror_protected_branches: false,
              mirror_branch_regex: nil,
              mirror_overwrites_diverged_branches: false,
              mirror_trigger_builds: true
            }
          )

          auditor.execute
        end
      end

      context 'when pull mirroring stays disabled' do
        it 'does not audit' do
          auditor = described_class.new(user, project)

          project.update!(import_url: 'https://example.com/group/project.git', mirror_trigger_builds: true)

          expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

          auditor.execute
        end
      end
    end

    context 'when the project is a pull mirror' do
      let_it_be_with_reload(:project) do
        create(:project, :mirror, import_url: 'https://example.com/group/project.git')
      end

      let(:url) { 'https://example.com/group/project.git' }
      let!(:mirror_user_id) { project.mirror_user_id }

      it 'audits each changed setting' do
        auditor = described_class.new(user, project)

        project.update!(
          mirror_user_id: other_user.id,
          mirror_branch_regex: 'feature-.*',
          mirror_overwrites_diverged_branches: true,
          mirror_trigger_builds: true
        )

        expect_update_audit(
          "Changed pull mirror mirror_user_id from #{mirror_user_id} to #{other_user.id}",
          { change: 'mirror_user_id', from: mirror_user_id, to: other_user.id }
        )
        expect_update_audit(
          'Changed pull mirror mirror_branch_regex to feature-.*',
          { change: 'mirror_branch_regex', from: nil, to: 'feature-.*' }
        )
        expect_update_audit(
          'Changed pull mirror mirror_overwrites_diverged_branches from false to true',
          { change: 'mirror_overwrites_diverged_branches', from: false, to: true }
        )
        expect_update_audit(
          'Changed pull mirror mirror_trigger_builds from false to true',
          { change: 'mirror_trigger_builds', from: false, to: true }
        )

        auditor.execute
      end

      it 'audits a change to only mirroring protected branches' do
        auditor = described_class.new(user, project)

        project.update!(only_mirror_protected_branches: true)

        expect_update_audit(
          'Changed pull mirror only_mirror_protected_branches from false to true',
          { change: 'only_mirror_protected_branches', from: false, to: true }
        )

        auditor.execute
      end

      it 'audits a new URL as safe URLs and its credentials without their values' do
        auditor = described_class.new(user, project)

        project.update!(import_url: 'https://other-user:other-secret@other.example.com/copy.git')

        expect_update_audit(
          "Changed pull mirror url from #{url} to https://*****:*****@other.example.com/copy.git",
          { change: 'url', from: url, to: 'https://*****:*****@other.example.com/copy.git' }
        )
        expect_update_audit('Changed pull mirror credentials', { change: 'credentials' })

        auditor.execute
      end

      it 'audits a new authentication method by name and its key without its value' do
        auditor = described_class.new(user, project)

        project.build_or_assign_import_data(
          credentials: { auth_method: 'ssh_public_key', ssh_private_key: 'private key' }
        )
        project.save!

        expect_update_audit(
          'Changed pull mirror auth_method from password to ssh_public_key',
          { change: 'auth_method', from: 'password', to: 'ssh_public_key' }
        )
        expect_update_audit('Changed pull mirror credentials', { change: 'credentials' })

        auditor.execute
      end

      it 'audits new SSH host keys without their values' do
        auditor = described_class.new(user, project)

        project.build_or_assign_import_data(
          credentials: { ssh_known_hosts: 'example.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6' }
        )
        project.save!

        expect_update_audit('Changed pull mirror host_keys', { change: 'host_keys' })

        auditor.execute
      end

      it 'does not audit when the settings stay the same' do
        auditor = described_class.new(user, project)

        project.update!(description: 'New description', mirror_trigger_builds: false)

        expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

        auditor.execute
      end

      context 'when pull mirroring is disabled' do
        it 'audits the configuration the mirror had' do
          auditor = described_class.new(user, project)

          project.update!(mirror: false)

          expect_audit(
            'pull_mirror_destroyed',
            "Deleted pull mirror from #{url}",
            {
              url: url,
              mirror_user_id: mirror_user_id,
              auth_method: 'password',
              only_mirror_protected_branches: false,
              mirror_branch_regex: nil,
              mirror_overwrites_diverged_branches: false,
              mirror_trigger_builds: false
            }
          )

          auditor.execute
        end
      end

      context 'when the stored credentials cannot be decrypted' do
        before do
          allow(project.import_data).to receive(:credentials).and_raise(OpenSSL::Cipher::CipherError)
        end

        it 'audits the settings it can read' do
          auditor = described_class.new(user, project)

          project.update_column(:mirror_trigger_builds, true)

          expect_update_audit(
            'Changed pull mirror mirror_trigger_builds from false to true',
            { change: 'mirror_trigger_builds', from: false, to: true }
          )

          auditor.execute
        end
      end

      context 'when the stored URL cannot be parsed' do
        before do
          allow(project).to receive(:safe_import_url).and_raise(Addressable::URI::InvalidURIError)
        end

        it 'audits the settings it can read' do
          auditor = described_class.new(user, project)

          project.update_column(:mirror_trigger_builds, true)

          expect_update_audit(
            'Changed pull mirror mirror_trigger_builds from false to true',
            { change: 'mirror_trigger_builds', from: false, to: true }
          )

          auditor.execute
        end
      end
    end
  end
end
