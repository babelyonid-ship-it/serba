# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['CiJobTrace'], feature_category: :continuous_integration do
  include GraphqlHelpers

  let_it_be(:job) { create(:ci_build) }

  it 'has the correct fields' do
    expected_fields = [:html_summary, :size]

    expect(described_class).to have_graphql_fields(*expected_fields)
  end

  describe 'htmlSummary' do
    subject(:resolved_field) { resolve_field(:html_summary, job.trace, args: args) }

    context 'when trace contains few lines' do
      before do
        job.trace.set('BUILD TRACE')
      end

      context 'when last_lines is set to 10' do
        let(:args) { { last_lines: 10 } }

        it 'shows the correct trace contents' do
          expect_next_instance_of(Gitlab::Ci::Trace) do |trace|
            expect(trace).to receive(:html).with(last_lines: 10, max_size: 16384).and_call_original
          end

          is_expected.to eq('<span>BUILD TRACE</span>')
        end
      end
    end

    context 'when trace contains many lines' do
      before do
        job.trace.set((1..200).map { |i| "Line #{i}" }.join("\n"))
      end

      def expected_html_trace_contents(line_count)
        "<span>#{((200 - (line_count - 1))..200).map { |i| "Line #{i}" }.join('<br/>')}</span>"
      end

      context 'when last_lines is not set' do
        let(:args) { {} }

        it 'shows the last 10 lines of trace contents' do
          expect_next_instance_of(Gitlab::Ci::Trace) do |trace|
            expect(trace).to receive(:html).with(last_lines: 10, max_size: 16384).and_call_original
          end

          is_expected.to eq expected_html_trace_contents(10)
        end
      end

      context 'when last_lines is set to a negative number' do
        let(:args) { { last_lines: -10 } }

        it 'shows the last line of trace contents' do
          expect_next_instance_of(Gitlab::Ci::Trace) do |trace|
            expect(trace).to receive(:html).with(last_lines: 1, max_size: 16384).and_call_original
          end

          is_expected.to eq expected_html_trace_contents(1)
        end
      end

      context 'when last_lines is set to 10' do
        let(:args) { { last_lines: 10 } }

        it 'shows the correct trace contents' do
          expect_next_instance_of(Gitlab::Ci::Trace) do |trace|
            expect(trace).to receive(:html).with(last_lines: 10, max_size: 16384).and_call_original
          end

          is_expected.to eq expected_html_trace_contents(10)
        end
      end

      context 'when last_lines is set to 150' do
        let(:args) { { last_lines: 150 } }

        it 'shows the last 100 lines of trace contents' do
          expect_next_instance_of(Gitlab::Ci::Trace) do |trace|
            expect(trace).to receive(:html).with(last_lines: 100, max_size: 16384).and_call_original
          end

          is_expected.to eq expected_html_trace_contents(100)
        end
      end
    end

    context 'when trace contains long lines' do
      before do
        # Creates lines of "aaaaaaaa...aaaaaaaa"
        job.trace.set((1..20).map { (1..1024).map { "a" }.join("") }.join("\n"))
      end

      context 'when last_lines is lower than 16KB' do
        let(:args) { {} }

        it 'shows the whole lines' do
          expect_next_instance_of(Gitlab::Ci::Trace) do |trace|
            expect(trace).to receive(:html).with(last_lines: 10, max_size: 16384).and_call_original
          end

          is_expected.to eq "<span>#{(1..10).map { (1..1024).map { 'a' }.join('') }.join('<br/>')}</span>"
        end
      end

      context 'when last_lines is higher than 16KB' do
        let(:args) { { last_lines: 20 } }

        it 'shows only the latest byte' do
          expect_next_instance_of(Gitlab::Ci::Trace) do |trace|
            expect(trace).to receive(:html).with(last_lines: 20, max_size: 16384).and_call_original
          end

          is_expected.to eq "<span>#{(1..1009).map { 'a' }.join('')}<br/>" \
                            "#{(1..15).map { (1..1024).map { 'a' }.join('') }.join('<br/>')}</span>"
        end
      end

      context 'when trace is cut in middle of a line' do
        let(:args) { {} }

        before do
          stub_const('Types::Ci::JobTraceType::MAX_SIZE_B', 1536)
        end

        it 'shows only the latest byte' do
          expect_next_instance_of(Gitlab::Ci::Trace) do |trace|
            expect(trace).to receive(:html).with(last_lines: 10, max_size: 1536).and_call_original
          end

          is_expected.to eq "<span>#{(1..511).map { 'a' }.join('')}<br/>#{(1..1024).map { 'a' }.join('')}</span>"
        end
      end

      context 'when trace is cut at end of a line' do
        let(:args) { {} }

        before do
          stub_const('Types::Ci::JobTraceType::MAX_SIZE_B', 2050)
        end

        it 'shows only the latest byte' do
          expect_next_instance_of(Gitlab::Ci::Trace) do |trace|
            expect(trace).to receive(:html).with(last_lines: 10, max_size: 2050).and_call_original
          end

          is_expected.to eq "<span><br/>#{(1..2).map { (1..1024).map { 'a' }.join('') }.join('<br/>')}</span>"
        end
      end
    end

    context 'when trace contains multi-bytes UTF-8' do
      before do
        # Creates lines of 4 pound symbol, pound symbol is 2 byte wise in UTF-8
        # Append an "a" (1 byte character) at the end to cut in the middle of UTF-8
        job.trace.set((1..20).map { (1..4).map { "£" }.join("") }.join("\n"))
      end

      context 'when cut in the middle of a codepoint' do
        before do
          stub_const('Types::Ci::JobTraceType::MAX_SIZE_B', 5)
        end

        let(:args) { {} }

        it 'shows a single "invalid utf-8" symbol' do
          expect_next_instance_of(Gitlab::Ci::Trace) do |trace|
            expect(trace).to receive(:html).with(last_lines: 10, max_size: 5).and_call_original
          end

          is_expected.to eq "<span>�££</span>"
        end
      end
    end
  end

  describe 'size' do
    subject(:resolved_field) { resolve_field(:size, job.trace) }

    context 'when the job has no trace' do
      it { is_expected.to eq(0) }
    end

    context 'when the trace is live' do
      before do
        job.trace.set('BUILD TRACE')
      end

      it 'returns the number of bytes written so far' do
        is_expected.to eq(11)
      end

      context 'when more output is appended' do
        before do
          job.trace.append(' continues', 11)
        end

        it { is_expected.to eq(21) }
      end
    end

    context 'when the trace contains multi-byte characters' do
      before do
        job.trace.set('££')
      end

      it 'counts bytes, not characters' do
        is_expected.to eq(4)
      end
    end

    context 'when the live trace is stored in chunks', :clean_gitlab_redis_trace_chunks do
      let(:job) { create(:ci_build, :running) }
      let(:chunk_size) { Ci::BuildTraceChunk::CHUNK_SIZE }

      before do
        stub_application_setting(ci_job_live_trace_enabled: true)
        job.trace.set('BUILD TRACE')
      end

      it 'returns the number of bytes written so far', :aggregate_failures do
        expect(job.trace_chunks.pluck(:data_store)).to eq(['redis_trace_chunks'])

        is_expected.to eq(11)
      end

      context 'when more output is appended' do
        before do
          job.trace.append(' continues', 11)
        end

        it { is_expected.to eq(21) }
      end

      context 'when the trace spans more than one chunk' do
        before do
          job.trace.set('a' * (chunk_size + 5))
        end

        it 'adds the last chunk to the full chunks before it', :aggregate_failures do
          expect(job.trace_chunks.count).to eq(2)

          is_expected.to eq(chunk_size + 5)
        end
      end

      # A chunk that is not full is persisted only once the runner has sent the
      # final state of the job, which is what `UpdateBuildStateService` does.
      context 'when the last chunk is persisted to the database' do
        before do
          create(:ci_build_pending_state, build: job)
          job.trace_chunks.each(&:persist_data!)
        end

        it 'returns the size of the persisted chunk', :aggregate_failures do
          expect(job.trace_chunks.pluck(:data_store)).to eq(['database'])

          is_expected.to eq(11)
        end
      end

      context 'when the last chunk is persisted to object storage' do
        before do
          stub_artifacts_object_storage
          create(:ci_build_pending_state, build: job)
          job.trace_chunks.each(&:persist_data!)
        end

        it 'returns the size of the persisted chunk', :aggregate_failures do
          expect(job.trace_chunks.pluck(:data_store)).to eq(['fog'])

          is_expected.to eq(11)
        end
      end
    end

    context 'when the trace is archived' do
      let_it_be(:job) { create(:ci_build, :trace_artifact) }

      it 'returns the size of the trace artifact', :aggregate_failures do
        is_expected.to eq(job.job_artifacts_trace.size)
        is_expected.to be > 0
      end
    end
  end
end
