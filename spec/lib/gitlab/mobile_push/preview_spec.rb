# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::MobilePush::Preview, feature_category: :mobile do
  let_it_be(:user) { create(:user) }
  let_it_be(:author) { create(:user) }
  let_it_be_with_reload(:project) { create(:project, :repository) }
  let_it_be_with_reload(:merge_request) { create(:merge_request, source_project: project) }

  before_all do
    project.add_developer(user)
  end

  describe '#to_h' do
    context 'with a todo type that has no preview' do
      let(:todo) { create(:todo, :mentioned, user: user, author: author, project: project, target: merge_request) }

      it 'is empty' do
        expect(described_class.new(todo).to_h).to eq({})
      end
    end

    context 'with a failed pipeline' do
      let_it_be_with_reload(:pipeline) { create(:ci_pipeline, :failed, project: project) }
      let_it_be(:build_stage) { create(:ci_stage, pipeline: pipeline, name: 'build', position: 0, status: :success) }
      let_it_be(:test_stage) { create(:ci_stage, pipeline: pipeline, name: 'test', position: 1, status: :failed) }
      let_it_be(:deploy_stage) { create(:ci_stage, pipeline: pipeline, name: 'deploy', position: 2, status: :skipped) }

      let_it_be(:lint) do
        create(:ci_build, :failed, :allowed_to_fail, pipeline: pipeline, ci_stage: build_stage, stage_idx: 0,
          name: 'lint')
      end

      let_it_be(:downstream) do
        create(:ci_bridge, :failed, pipeline: pipeline, ci_stage: test_stage, stage_idx: 1, name: 'downstream')
      end

      let_it_be_with_reload(:rspec) do
        create(:ci_build, :failed, :trace_artifact, pipeline: pipeline, ci_stage: test_stage, stage_idx: 1,
          name: 'rspec', failure_reason: :script_failure)
      end

      let(:todo) { create(:todo, :build_failed, user: user, author: author, project: project, target: merge_request) }

      subject(:preview) { described_class.new(todo, pipeline: pipeline).to_h }

      def create_first_failed_build(log: nil)
        build = create(:ci_build, :failed, pipeline: pipeline, ci_stage: build_stage, stage_idx: 0, name: 'compile')
        build.trace.set(log) if log
        build
      end

      it 'lists the stages up to the last one that ran' do
        expect(preview[:stages]).to eq([
          { name: 'build', status: 'success' },
          { name: 'test', status: 'failed' }
        ])
      end

      it 'lists the failures that failed the pipeline before the allowed ones' do
        expect(preview[:failed_jobs]).to eq([
          { name: 'downstream', stage: 'test' },
          { name: 'rspec', stage: 'test', failure_reason: 'script_failure' },
          { name: 'lint', stage: 'build', allow_failure: true }
        ])
        expect(preview[:failed_jobs_count]).to eq(3)
      end

      it 'leaves a retried failure out' do
        create(:ci_build, :failed, :retried, pipeline: pipeline, ci_stage: test_stage, stage_idx: 1, name: 'rspec')

        expect(preview[:failed_jobs].pluck(:name)).to eq(%w[downstream rspec lint])
        expect(preview[:failed_jobs_count]).to eq(3)
      end

      it 'keeps the failures that failed the pipeline when it has more failed jobs than are loaded' do
        stub_const("#{described_class}::FAILED_JOBS_LIMIT", 2)

        expect(preview[:failed_jobs].pluck(:name)).to eq(%w[downstream rspec])
      end

      it 'names the first failed job with a log and gives the end of that log' do
        expect(preview).to include(log_job_id: rspec.id, log_job: 'rspec')
        expect(preview[:log_tail].lines.size).to be <= described_class::LOG_LINES
        expect(preview[:log_tail]).to be_present
        expect(preview[:log_tail]).not_to include("\e[", 'section_start', 'section_end')
      end

      it 'caps the lines of the log' do
        create_first_failed_build(log: "#{'x' * 500}\n" * 30)

        expect(preview[:log_job]).to eq('compile')
        expect(preview[:log_tail].lines.map(&:chomp)).to all(satisfy { |line|
          line.bytesize <= described_class::LOG_LINE_BYTES
        })
        expect(preview[:log_tail].lines.size).to eq(described_class::LOG_LINES)
      end

      it 'reads only the end of a log that ends in one long line' do
        stub_const("#{described_class}::LOG_BYTES_READ", 64)
        create_first_failed_build(log: "first line\n#{'x' * 1_000}")

        expect(preview[:log_tail]).to eq('x' * 64)
      end

      it 'gives the end of a log when the bytes read start inside a character' do
        stub_const("#{described_class}::LOG_BYTES_READ", 63)
        create_first_failed_build(log: "first line\n#{'é' * 100}")

        expect(preview[:log_tail]).to end_with('é' * 31)
        expect(preview[:log_tail]).to be_valid_encoding
      end

      it 'drops the partial first line when the read stopped inside a line' do
        stub_const("#{described_class}::LOG_BYTES_READ", 40)
        create_first_failed_build(log: "#{'x' * 100}\nsecond line\nthird line")

        expect(preview[:log_tail]).to eq("second line\nthird line")
      end

      it 'drops the partial first line when the read started inside a character' do
        stub_const("#{described_class}::LOG_BYTES_READ", 40)
        create_first_failed_build(log: "#{'é' * 100}\nsecond line\nthird line")

        expect(preview[:log_tail]).to eq("second line\nthird line")
      end

      it 'gives no log tail when dropping the partial first line leaves nothing' do
        stub_const("#{described_class}::LOG_BYTES_READ", 40)
        create_first_failed_build(log: "#{'x' * 100}\n")

        expect(preview.keys).not_to include(:log_tail)
      end

      it 'keeps the first line when the whole log was read' do
        create_first_failed_build(log: "first line\nsecond line")

        expect(preview[:log_tail]).to eq("first line\nsecond line")
      end

      it 'keeps the rest of the preview when the log cannot be read' do
        allow_next_instance_of(Gitlab::Ci::Trace) do |trace|
          allow(trace).to receive(:read).and_raise(StandardError, 'boom')
        end
        allow(Gitlab::ErrorTracking).to receive(:track_exception)

        expect(preview).to include(log_job: 'rspec', failed_jobs_count: 3)
        expect(preview.keys).not_to include(:log_tail)
        expect(Gitlab::ErrorTracking).to have_received(:track_exception)
          .with(an_instance_of(StandardError), hash_including(:todo_id, :job_id)).at_least(:once)
      end

      it 'leaves the tail out when the log is blank' do
        create_first_failed_build(log: " \n\n")

        expect(preview).to include(log_job: 'compile')
        expect(preview.keys).not_to include(:log_tail)
      end

      it 'asks only the first failed jobs for a log' do
        stub_const("#{described_class}::LOG_JOBS_CHECKED", 1)
        create_first_failed_build

        expect(preview.keys).not_to include(:log_job_id, :log_job, :log_tail)
        expect(preview[:failed_jobs_count]).to eq(4)
      end

      it 'keeps the last stages of a long pipeline' do
        stub_const("#{described_class}::MAX_STAGES", 1)

        expect(preview[:stages]).to eq([{ name: 'test', status: 'failed' }])
      end

      context 'when no stage ran' do
        before do
          allow(pipeline).to receive(:stages).and_return([
            instance_double(Ci::Stage, name: 'build', status: 'created'),
            instance_double(Ci::Stage, name: 'test', status: 'skipped')
          ])
        end

        it 'lists no stages' do
          expect(preview.keys).not_to include(:stages)
        end
      end

      context 'when the first failed job has a log the user cannot read' do
        let_it_be(:reporter) { create(:user, reporter_of: project) }

        let(:todo) do
          create(:todo, :build_failed, user: reporter, author: author, project: project, target: merge_request)
        end

        it 'names the next failed job with a readable log' do
          create_first_failed_build(log: 'x').enable_debug_trace!

          expect(preview).to include(log_job: 'rspec', log_job_id: rspec.id)
        end
      end

      context 'when the user can read the pipeline but not the log' do
        let_it_be(:reporter) { create(:user, reporter_of: project) }

        let(:todo) do
          create(:todo, :build_failed, user: reporter, author: author, project: project, target: merge_request)
        end

        before do
          # The log of a job in debug mode is for Developers and above.
          rspec.enable_debug_trace!
        end

        it 'leaves the log out and keeps the rest' do
          expect(Ability.allowed?(reporter, :read_pipeline, pipeline)).to be(true)
          expect(preview.keys).not_to include(:log_job_id, :log_job, :log_tail)
          expect(preview[:failed_jobs_count]).to eq(3)
        end
      end

      context 'when no failed job has a log' do
        before do
          allow_next_found_instance_of(::Ci::Build) do |build|
            allow(build).to receive(:has_trace?).and_return(false)
          end
        end

        it 'names no log job' do
          expect(preview.keys).not_to include(:log_job_id, :log_job, :log_tail)
          expect(preview[:failed_jobs_count]).to eq(3)
        end
      end

      context 'when the user cannot read the pipeline' do
        let(:todo) do
          create(:todo, :build_failed, user: create(:user), author: author, project: project, target: merge_request)
        end

        it 'is empty' do
          expect(preview).to eq({})
        end
      end

      context 'without a pipeline' do
        subject(:preview) { described_class.new(todo).to_h }

        it 'is empty' do
          expect(preview).to eq({})
        end
      end

      context 'when building the preview fails' do
        before do
          allow(pipeline).to receive(:stages).and_raise(StandardError, 'boom')
          allow(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception)
        end

        it 'reports the error and is empty' do
          expect(preview).to eq({})
          expect(Gitlab::ErrorTracking).to have_received(:track_and_raise_for_dev_exception)
            .with(an_instance_of(StandardError), todo_id: todo.id)
        end
      end
    end

    context 'with a review request' do
      let(:todo) do
        create(:todo, :review_requested, user: user, author: author, project: project, target: merge_request)
      end

      subject(:preview) { described_class.new(todo).to_h }

      it 'describes the size of the change' do
        stats = merge_request.diff_stats.to_a

        expect(preview).to include(
          source_branch: merge_request.source_branch,
          target_branch: merge_request.target_branch,
          additions: stats.sum(&:additions),
          deletions: stats.sum(&:deletions),
          files_changed: stats.size,
          commits: merge_request.commits_count
        )
        expect(stats).not_to be_empty
      end

      it 'lists the largest files first' do
        sizes = preview[:files].map { |file| file[:additions] + file[:deletions] }

        expect(preview[:files].size).to be_between(1, described_class::MAX_FILES)
        expect(sizes).to eq(sizes.sort.reverse)
        expect(preview[:files].first.keys).to contain_exactly(:path, :additions, :deletions)
      end

      it 'lists the four largest files' do
        sizes = [5, 90, 1, 40, 7, 60, 3]
        stats = sizes.each_with_index.map do |size, index|
          Gitaly::DiffStats.new(path: "file#{index}.rb", additions: size, deletions: 0)
        end
        allow(merge_request).to receive(:diff_stats).and_return(stats)

        expect(preview[:files].pluck(:path)).to eq(%w[file1.rb file5.rb file3.rb file4.rb])
        expect(preview[:files_changed]).to eq(7)
      end

      it 'keeps the end of a long path' do
        long_path = "#{'directory/' * 20}file.rb"
        stat = Gitaly::DiffStats.new(path: long_path, additions: 1, deletions: 0)
        allow(merge_request).to receive(:diff_stats).and_return([stat])

        path = preview[:files].first[:path]

        expect(path).to start_with('…').and end_with('directory/file.rb')
        expect(path.bytesize).to be <= described_class::PATH_BYTES
      end

      it 'reads the sizes once for the reviewers of one merge request', :request_store do
        other_todo = create(:todo, :review_requested, user: author, author: user, project: project,
          target: merge_request)

        expect(merge_request).to receive(:diff_stats).once.and_call_original

        expect([todo, other_todo].map { |reviewer_todo| described_class.new(reviewer_todo).to_h })
          .to all(include(:additions, :files_changed))
      end

      context 'when reading the sizes raises' do
        before do
          allow(merge_request).to receive(:diff_stats).and_raise(Gitlab::Git::ResourceExhaustedError, 'busy')
          allow(Gitlab::ErrorTracking).to receive(:track_exception)
        end

        it 'keeps the rest of the preview and reports the error' do
          expect(preview).to include(source_branch: merge_request.source_branch, commits: merge_request.commits_count)
          expect(preview.keys).not_to include(:additions, :files)
          expect(Gitlab::ErrorTracking).to have_received(:track_exception)
            .with(an_instance_of(Gitlab::Git::ResourceExhaustedError), hash_including(:todo_id, :merge_request_id))
        end
      end

      context 'when the change is over the diff limits' do
        before do
          merge_request.merge_request_diff.update_column(:state, :overflow)
        end

        it 'leaves the sizes out without asking Gitaly for them' do
          expect(merge_request).not_to receive(:diff_stats)

          expect(preview).to include(source_branch: merge_request.source_branch, commits: merge_request.commits_count)
          expect(preview.keys).not_to include(:additions, :deletions, :files_changed, :files)
        end
      end

      context 'when the sizes cannot be read' do
        before do
          allow(merge_request).to receive(:diff_stats).and_return(Gitlab::Git::DiffStatsCollection.new([]))
        end

        it 'leaves them out' do
          expect(preview).to include(commits: merge_request.commits_count)
          expect(preview.keys).not_to include(:additions, :deletions, :files_changed, :files)
        end
      end

      context 'with a head pipeline' do
        let_it_be(:head_pipeline) do
          create(:ci_pipeline, :success, project: project, ref: merge_request.source_branch,
            sha: merge_request.diff_head_sha, head_pipeline_of: merge_request)
        end

        it 'gives its status' do
          expect(preview[:pipeline_status]).to eq('success')
        end

        it 'leaves the status out when the user cannot read the pipeline' do
          project.project_feature.update!(builds_access_level: ProjectFeature::DISABLED)

          expect(preview).not_to have_key(:pipeline_status)
        end
      end

      context 'when the target is not a merge request' do
        let_it_be(:issue) { create(:issue, project: project) }
        let(:todo) { create(:todo, :review_requested, user: user, author: author, project: project, target: issue) }

        it 'is empty' do
          expect(preview).to eq({})
        end
      end
    end
  end
end
