# frozen_string_literal: true

require 'spec_helper'

RSpec.describe PackageMetadata::AdvisoryScanService, :clean_gitlab_redis_shared_state,
  feature_category: :software_composition_analysis do
  describe '.execute', :freeze_time do
    # Loaded as the worker loads it, so the marker has the stored precision.
    subject(:execute) { described_class.execute(PackageMetadata::Advisory.find(advisory.id)) }

    let_it_be(:advisory) { create(:pm_advisory) }

    let(:scanner) { ::Gitlab::VulnerabilityScanning::AdvisoryScanner }

    before do
      allow(scanner).to receive(:scan_projects_for).and_return(true)
      allow(Gitlab::AppJsonLogger).to receive(:info).and_call_original
    end

    shared_examples 'scans the advisory' do
      it 'scans the advisory' do
        execute

        expect(scanner).to have_received(:scan_projects_for).with(advisory)
      end
    end

    it_behaves_like 'scans the advisory'

    it 'records when the scan started' do
      execute

      expect(advisory.last_scan_started_at).to eq(Time.current)
    end

    context 'when the advisory is marked' do
      let_it_be(:advisory) { create(:pm_advisory, scan_queued_at: 1.minute.ago) }

      it 'clears the marker after the scan' do
        execute

        expect(advisory.reload.scan_queued_at).to be_nil
      end

      context 'when another scan is queued during the scan' do
        before do
          allow(scanner).to receive(:scan_projects_for) do
            PackageMetadata::Advisory.mark_scan_queued!([advisory.id])
            true
          end
        end

        it 'keeps the marker' do
          execute

          expect(advisory.reload.scan_queued_at).to be_present
        end
      end

      context 'when the advisory is re-imported unchanged during the scan' do
        before do
          allow(scanner).to receive(:scan_projects_for) do
            PackageMetadata::Advisory.find(advisory.id).touch
            true
          end
        end

        it 'clears the marker' do
          execute

          expect(advisory.reload.scan_queued_at).to be_nil
        end
      end

      context 'when the scan raises' do
        before do
          allow(scanner).to receive(:scan_projects_for).and_raise(StandardError)
        end

        it 'keeps the marker and records no scan' do
          expect { execute }.to raise_error(StandardError)
          expect(advisory.reload.scan_queued_at).to be_present
          expect(advisory.last_scan_started_at).to be_nil
        end
      end
    end

    context 'when a complete scan was recorded' do
      let(:last_scan_started_at) { 1.hour.ago }

      before do
        advisory.record_scan_started!(last_scan_started_at)
      end

      it 'skips the scan and logs it' do
        execute

        expect(scanner).not_to have_received(:scan_projects_for)
        expect(Gitlab::AppJsonLogger).to have_received(:info).with(
          message: 'Skipped scan for already scanned advisory', advisory_id: advisory.id,
          source_xid: advisory.source_xid, advisory_xid: advisory.advisory_xid,
          last_scan_started_at: last_scan_started_at.iso8601(3))
      end

      context 'when the advisory is marked' do
        let_it_be(:advisory) { create(:pm_advisory, scan_queued_at: 1.minute.ago) }

        it_behaves_like 'scans the advisory'

        context 'when the scan is incomplete' do
          before do
            allow(scanner).to receive(:scan_projects_for).and_return(false)
            allow(Gitlab::AppJsonLogger).to receive(:warn).and_call_original
          end

          it 'drops the recorded scan, clears the marker and logs it' do
            execute

            expect(advisory.last_scan_started_at).to be_nil
            expect(advisory.reload.scan_queued_at).to be_nil
            expect(Gitlab::AppJsonLogger).to have_received(:warn).with(
              message: 'Incomplete advisory scan', advisory_id: advisory.id,
              source_xid: advisory.source_xid, advisory_xid: advisory.advisory_xid)
          end

          it 'scans a queued copy again' do
            2.times { described_class.execute(PackageMetadata::Advisory.find(advisory.id)) }

            expect(scanner).to have_received(:scan_projects_for).twice
          end
        end
      end

      context 'when the recorded scan cannot be read' do
        before do
          allow(Gitlab::Redis::SharedState).to receive(:with).and_raise(RedisClient::CannotConnectError)
        end

        it_behaves_like 'scans the advisory'
      end

      %i[skip_redundant_advisory_scans skip_unchanged_advisory_scans].each do |flag|
        context "when the #{flag} feature flag is disabled" do
          before do
            stub_feature_flags(flag => false)
          end

          it_behaves_like 'scans the advisory'

          it 'does not record the scan' do
            expect { execute }.not_to change { advisory.last_scan_started_at }
          end
        end
      end
    end
  end
end
