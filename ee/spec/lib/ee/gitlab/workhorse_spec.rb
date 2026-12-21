# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Workhorse, feature_category: :source_code_management do
  describe '.git_http_ok' do
    let_it_be(:group) { create(:group) }
    let_it_be(:project) { create(:project, namespace: group) }
    let_it_be(:user) { create(:user) }

    let(:repository) { project.repository }
    let(:repo_type) { Gitlab::GlRepository::PROJECT }
    let(:action) { 'git_upload_pack' }
    let(:geo_replication) { false }

    subject(:call_metadata) do
      travel_to(Time.utc(2026, 12, 4)) do
        described_class.git_http_ok(repository, repo_type, user, action, geo_replication: geo_replication)
          .dig(:GitalyServer, :call_metadata)
      end
    end

    context 'when the plan has a limit' do
      before do
        create(:plan_limits, :default_plan, git_egress_bytes_per_month: 10.gigabytes, git_egress_limit_mode: 'hard')
      end

      it 'adds the egress limit to the call metadata of upload-pack' do
        expect(call_metadata).to include(
          'gitlab-egress-root-namespace-id' => group.id.to_s,
          'gitlab-egress-limit-bytes' => 10.gigabytes.to_s,
          'gitlab-egress-mode' => 'hard',
          'gitlab-egress-period' => '2026-12'
        )
      end

      it 'keeps the rest of the call metadata' do
        expect(call_metadata).to include('user_id' => "user-#{user.id}", 'username' => user.username)
      end

      context 'for upload-pack as a symbol, as for SSH through Workhorse and Geo' do
        let(:action) { :git_upload_pack }

        it 'adds the egress limit' do
          expect(call_metadata).to include('gitlab-egress-root-namespace-id' => group.id.to_s)
        end
      end

      context 'for a Geo secondary replicating the repository' do
        let(:geo_replication) { true }
        let(:user) { nil }

        it 'adds no egress limit' do
          expect(call_metadata.keys).not_to include(start_with('gitlab-egress-'))
        end
      end

      context 'when git_egress_hard_limit is disabled' do
        before do
          stub_feature_flags(git_egress_hard_limit: false)
        end

        it 'adds no egress limit' do
          expect(call_metadata.keys).not_to include(start_with('gitlab-egress-'))
        end
      end

      context 'for receive-pack' do
        let(:action) { 'git_receive_pack' }

        it 'adds no egress limit' do
          expect(call_metadata.keys).not_to include(start_with('gitlab-egress-'))
        end
      end

      context 'for info/refs' do
        let(:action) { 'info_refs' }

        it 'adds no egress limit' do
          expect(call_metadata.keys).not_to include(start_with('gitlab-egress-'))
        end
      end

      context 'for a wiki' do
        let(:repository) { project.wiki.repository }
        let(:repo_type) { Gitlab::GlRepository::WIKI }

        it 'adds no egress limit' do
          expect(call_metadata.keys).not_to include(start_with('gitlab-egress-'))
        end
      end
    end

    context 'when the plan has no limit' do
      it 'adds no egress limit' do
        expect(call_metadata.keys).not_to include(start_with('gitlab-egress-'))
      end
    end
  end
end
