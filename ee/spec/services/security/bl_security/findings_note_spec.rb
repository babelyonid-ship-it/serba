# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::BlSecurity::FindingsNote, feature_category: :vulnerability_management do
  using RSpec::Parameterized::TableSyntax

  include_context 'with bl_security enabled for the instance'

  let_it_be(:project) { create(:project, :repository, :public) }
  let_it_be(:scanner) do
    create(:vulnerabilities_scanner, project: project, external_id: 'gitlab_bl_security_analyzer')
  end

  let(:merge_request) do
    create(:merge_request, source_project: project, target_project: project, source_branch: 'feature',
      target_branch: 'master')
  end

  let!(:pipeline) { workload_pipeline }
  let!(:earlier_scan) { workload_scan(pipeline) }
  let!(:security_scan) { workload_scan(pipeline) }

  let(:finding_data) do
    { 'name' => 'Missing ownership check', 'location' => { 'file' => 'app/models/order.rb', 'start_line' => 42 } }
  end

  subject(:note) { described_class.new(security_scan, merge_request) }

  # @note BLSA reports from a duo_workflow workload pipeline, as Security::AgenticAnalyzer reads it.
  def workload_pipeline(sha: merge_request.diff_head_sha)
    create(:ci_pipeline, :success, project: project, ref: "refs/workloads/#{SecureRandom.hex(4)}", sha: sha,
      source: :duo_workflow).tap do |workload|
      create(:duo_workflows_workload, workload: create(:ci_workload, pipeline: workload),
        workflow: create(:duo_workflows_workflow, project: project,
          workflow_definition: Ai::Catalog::FoundationalFlow::BL_SECURITY_FLOW_REFERENCE))
    end
  end

  def workload_scan(workload)
    create(:security_scan, scan_type: :sast, status: :succeeded, project: project, pipeline: workload,
      build: create(:ci_build, :success, pipeline: workload, project: project))
  end

  def create_finding(scan: security_scan, **attributes)
    create(:security_finding, scan: scan, scanner_id: scanner.id, severity: :high,
      finding_data: finding_data, **attributes)
  end

  it 'lists the finding with its severity and location' do
    create_finding

    expect(note.to_s).to start_with('Business logic security scan found **1 new finding** in this merge request.')
      .and include('**High** `Missing ownership check` (`app/models/order.rb:42`)')
  end

  it 'counts several findings and ends with the scan marker' do
    create_finding
    create_finding(finding_data: finding_data.merge('name' => 'Unchecked role'))

    expect(note.to_s).to start_with('Business logic security scan found **2 new findings** in this merge request.')
      .and include('`Missing ownership check`', '`Unchecked role`')
      .and include('Fix the reported code and re-run the scan on the merge request.')
      .and end_with(described_class.marker(security_scan))
  end

  it 'lists the most severe findings first and counts the rest past the cap', :aggregate_failures do
    stub_const("#{described_class}::MAX_LISTED_FINDINGS", 1)
    create_finding(severity: :low, finding_data: finding_data.merge('name' => 'Verbose error'))
    create_finding(severity: :critical, finding_data: finding_data.merge('name' => 'Unchecked role'))

    expect(note.to_s).to include("**Critical** `Unchecked role` (`app/models/order.rb:42`)\n\n" \
      '1 more finding is not listed.')
      .and exclude('Verbose error')
  end

  where(:location, :rendered) do
    { 'file' => 'app/models/order.rb', 'start_line' => 42 } | '`Missing ownership check` (`app/models/order.rb:42`)'
    { 'file' => 'app/models/order.rb' }                     | '`Missing ownership check` (`app/models/order.rb`)'
    { 'start_line' => 42 }                                  | "`Missing ownership check`\n"
    nil                                                     | "**High** `Missing ownership check`\n"
  end

  with_them do
    it 'renders only the location parts the report has' do
      create_finding(finding_data: finding_data.merge('location' => location).compact)

      expect(note.to_s).to include(rendered)
    end
  end

  it 'keeps a multi-line name inside its code span' do
    create_finding(finding_data: finding_data.merge('name' => "Missing `check`\n\n@all /close"))

    expect(note.to_s).to include('**High** `Missing check @all /close` (`app/models/order.rb:42`)')
  end

  it 'does not list a finding an earlier build of the same pipeline reported' do
    create_finding(scan: earlier_scan, uuid: create_finding.uuid)

    expect(note.new_findings).to be_empty
  end

  it 'lists a finding only a later build of the same pipeline reported' do
    finding = create_finding
    create_finding(scan: workload_scan(pipeline), uuid: finding.uuid)

    expect(note.new_findings).to contain_exactly(finding)
  end

  it 'lists a finding when its own pipeline is the latest scan of the target branch' do
    finding = create_finding
    allow(Security::AgenticAnalyzer).to receive(:latest_branch_scan_pipelines_for).and_return([pipeline])

    expect(note.new_findings).to contain_exactly(finding)
  end

  it 'lists a finding only another scanner reported' do
    finding = create_finding
    other_scanner = create(:vulnerabilities_scanner, project: project, external_id: 'semgrep')
    create(:security_finding, scan: earlier_scan, scanner_id: other_scanner.id, uuid: finding.uuid)

    expect(note.new_findings).to contain_exactly(finding)
  end

  describe 'comparison' do
    # The compared pipeline and its scan exist before the scan's own pipeline.
    let!(:pipeline) do
      other_scan
      workload_pipeline
    end

    let(:other_scan) { workload_scan(workload_pipeline(sha: other_sha)) }

    before do
      create_finding(scan: other_scan, uuid: create_finding.uuid)
    end

    context 'with an earlier workload pipeline at the merge request head' do
      let(:other_sha) { merge_request.diff_head_sha }

      it { expect(note.new_findings).to be_empty }
    end

    context 'with the latest scan of the target branch' do
      let(:other_sha) { project.commit(merge_request.target_branch).id }

      it { expect(note.new_findings).to be_empty }

      context 'when that scan was stored after this one' do
        let!(:pipeline) { workload_pipeline }

        it { expect(note.new_findings).to be_empty }
      end
    end

    context 'with a workload pipeline at a commit neither branch has' do
      let(:other_sha) { project.commit('fix').id }

      it { expect(note.new_findings.size).to eq(1) }
    end
  end

  it 'lists a finding only a later workload pipeline reported' do
    finding = create_finding
    create_finding(scan: workload_scan(workload_pipeline), uuid: finding.uuid)

    expect(note.new_findings).to contain_exactly(finding)
  end

  it 'does not list a finding a later push reported before this scan was stored' do
    finding_uuid = SecureRandom.uuid
    create_finding(scan: workload_scan(workload_pipeline(sha: project.commit('fix').id)), uuid: finding_uuid)
    merge_request.merge_request_diffs.create!(head_commit_sha: project.commit('fix').id, state: :collected)
    stale_scan = workload_scan(pipeline)
    create_finding(scan: stale_scan, uuid: finding_uuid)

    expect(described_class.new(stale_scan, merge_request.reload).new_findings).to be_empty
  end
end
