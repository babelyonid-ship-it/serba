# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::FoundationalFlow::BlSecurity::Context, feature_category: :duo_agent_platform do
  include ProjectForksHelper

  let(:schema_path) do
    Rails.root.join('app/validators/json_schemas/agent_platform/agent_platform_bl_security_context/1.0.0.json')
  end

  let(:schema) { JSONSchemer.schema(schema_path) }

  let_it_be(:project) { create(:project, :repository) }

  let(:goal) { nil }
  let(:primary_branch) { project.default_branch_or_main }
  let(:user) { nil }

  subject(:fields) do
    described_class.call(
      runtime_context: Ai::DuoWorkflows::AdditionalContext::RuntimeContext.new(
        project: project,
        resource: nil,
        goal: goal,
        primary_branch: primary_branch,
        user: user
      )
    )
  end

  include_context 'with bl_security enabled for the instance'

  shared_examples 'a schema-conformant context' do
    it 'is valid against the schema' do
      expect(schema.valid?(fields)).to be(true), schema.validate(fields).to_a.inspect
    end
  end

  shared_examples 'no context' do
    it 'returns nil without reading the variables' do
      expect(project).not_to receive(:variables)

      expect(fields).to be_nil
    end
  end

  describe 'gating' do
    before do
      create(:ci_variable, project: project, key: 'BL_SCAN_EFFORT', value: 'high')
      create(:ci_variable, project: project, key: 'BL_TARGET_FILES', value: 'lib/')
    end

    context 'when the flag is enabled and the run checks out a non-default branch' do
      let(:primary_branch) { 'feature' }

      include_examples 'a schema-conformant context'

      it 'includes both dials' do
        expect(fields).to eq("scan_effort" => 'high', "target_files" => 'lib/')
      end

      it 'ignores a duplicate key scoped to a specific environment' do
        create(:ci_variable, project: project, key: 'BL_SCAN_EFFORT', value: 'low', environment_scope: 'production')

        expect(fields).to include("scan_effort" => 'high')
      end
    end

    context 'when there is no project' do
      subject(:fields) do
        described_class.call(
          runtime_context: Ai::DuoWorkflows::AdditionalContext::RuntimeContext.new(
            project: nil, resource: nil, goal: nil, primary_branch: nil, user: nil
          )
        )
      end

      it { is_expected.to be_nil }
    end

    context 'when the bl_security_analyzer feature flag is disabled' do
      before do
        stub_feature_flags(bl_security_analyzer: false)
      end

      include_examples 'no context'
    end
  end

  describe 'variables that are protected or file-typed' do
    let(:primary_branch) { 'feature' }

    where(:trait) { [:protected, :file] }

    with_them do
      it 'ignores them' do
        create(:ci_variable, trait, project: project, key: 'BL_SCAN_EFFORT', value: 'high')
        create(:ci_variable, trait, project: project, key: 'BL_TARGET_FILES', value: 'lib/')

        expect(fields).to eq("scan_effort" => 'low')
      end
    end
  end

  describe 'scan_effort' do
    include_examples 'a schema-conformant context'

    it 'defaults to low when BL_SCAN_EFFORT is unset' do
      expect(fields).to eq("scan_effort" => 'low')
    end

    it 'defaults to low when BL_SCAN_EFFORT is blank' do
      create(:ci_variable, project: project, key: 'BL_SCAN_EFFORT', value: '')

      expect(fields["scan_effort"]).to eq('low')
    end

    where(:value, :expected) do
      [
        %w[low low],
        %w[standard standard],
        %w[high high],
        %w[High high],
        [' STANDARD ', 'standard']
      ]
    end

    with_them do
      it 'sends a known BL_SCAN_EFFORT normalized' do
        create(:ci_variable, project: project, key: 'BL_SCAN_EFFORT', value: value)

        expect(::Gitlab::AppJsonLogger).not_to receive(:info)
        expect(fields["scan_effort"]).to eq(expected)
        expect(schema.valid?(fields)).to be(true)
      end
    end

    it 'sends low and logs once when BL_SCAN_EFFORT is not a known tier' do
      create(:ci_variable, project: project, key: 'BL_SCAN_EFFORT', value: 'maximum')

      expect(::Gitlab::AppJsonLogger).to receive(:info).once.with(
        hash_including(
          message: 'Business logic security scan: unknown BL_SCAN_EFFORT, using low',
          Labkit::Fields::GL_PROJECT_ID => project.id
        )
      )
      expect(fields["scan_effort"]).to eq('low')
      expect(schema.valid?(fields)).to be(true)
    end
  end

  describe '.scan_effort_for' do
    subject(:scan_effort) { described_class.scan_effort_for(project) }

    it 'defaults to low when BL_SCAN_EFFORT is unset' do
      expect(scan_effort).to eq('low')
    end

    it 'returns a known BL_SCAN_EFFORT normalized' do
      create(:ci_variable, project: project, key: 'BL_SCAN_EFFORT', value: ' High ')

      expect(scan_effort).to eq('high')
    end

    it 'returns low without logging when BL_SCAN_EFFORT is not a known tier' do
      create(:ci_variable, project: project, key: 'BL_SCAN_EFFORT', value: 'maximum')

      expect(::Gitlab::AppJsonLogger).not_to receive(:info)
      expect(scan_effort).to eq('low')
    end
  end

  describe 'target_files when the goal is a merge request IID' do
    let_it_be(:merge_request) { create(:merge_request, :simple, source_project: project) }

    let(:goal) { merge_request.iid.to_s }
    let(:primary_branch) { merge_request.source_branch }
    let(:target_files_class) { ::Ai::Catalog::FoundationalFlow::BlSecurity::TargetFiles }
    let(:changed_paths) do
      merge_request.merge_request_diff.merge_request_diff_files.reject(&:deleted_file).map(&:new_path)
    end

    def stub_target_files(paths, reason, source_branch = nil)
      allow(target_files_class).to receive(:for_goal).with(project: project, goal: goal)
        .and_return(target_files_class::Result.new(paths, reason, source_branch))
    end

    include_examples 'a schema-conformant context'

    it 'lists the files the merge request adds or modifies, one per line' do
      expect(changed_paths).not_to be_empty
      expect(fields["target_files"]).to eq(changed_paths.join("\n"))
    end

    context 'when BL_TARGET_FILES is set' do
      before do
        create(:ci_variable, project: project, key: 'BL_TARGET_FILES', value: 'lib/')
      end

      it 'uses the variable and does not read the diff' do
        expect(target_files_class).not_to receive(:for_goal)

        expect(fields["target_files"]).to eq('lib/')
      end
    end

    where(reason: [
      :diff_overflow, :too_many_paths, :diff_not_collected, :merge_request_not_found, :unsupported_path,
      :fork_merge_request
    ])

    with_them do
      before do
        stub_target_files(nil, reason)
      end

      it 'omits target_files and logs why' do
        allow(::Gitlab::AppJsonLogger).to receive(:info)
        expect(::Gitlab::AppJsonLogger).to receive(:info).with(
          hash_including(project_id: project.id, merge_request_iid: goal, reason: reason.to_s)
        )

        expect(fields.keys).not_to include("target_files")
        expect(schema.valid?(fields)).to be(true)
      end
    end

    context 'when the run checks out a branch other than the merge request source branch' do
      let(:primary_branch) { 'other-branch' }

      it 'omits target_files and logs the branch mismatch' do
        allow(::Gitlab::AppJsonLogger).to receive(:info)
        expect(::Gitlab::AppJsonLogger).to receive(:info).with(
          hash_including(project_id: project.id, merge_request_iid: goal, reason: 'branch_mismatch')
        )

        expect(fields.keys).not_to include("target_files")
        expect(schema.valid?(fields)).to be(true)
      end

      context 'when BL_TARGET_FILES is set' do
        before do
          create(:ci_variable, project: project, key: 'BL_TARGET_FILES', value: 'lib/')
        end

        it 'uses the variable' do
          expect(fields["target_files"]).to eq('lib/')
        end
      end
    end

    context 'when the merge request is from a fork' do
      let_it_be(:fork) { fork_project(project, nil, repository: true) }
      let_it_be(:fork_merge_request) do
        create(:merge_request, source_project: fork, target_project: project, source_branch: 'feature')
      end

      let(:goal) { fork_merge_request.iid.to_s }
      let(:primary_branch) { fork_merge_request.source_branch }

      it 'omits target_files and logs why' do
        allow(::Gitlab::AppJsonLogger).to receive(:info)
        expect(::Gitlab::AppJsonLogger).to receive(:info).with(
          hash_including(project_id: project.id, merge_request_iid: goal, reason: 'fork_merge_request')
        )

        expect(fields.keys).not_to include("target_files")
      end
    end

    context 'when the run checks out the default branch' do
      let(:primary_branch) { project.default_branch_or_main }

      it 'scans the whole repository and does not read the diff' do
        expect(target_files_class).not_to receive(:for_goal)

        expect(fields.keys).not_to include("target_files")
      end

      context 'when BL_TARGET_FILES is set' do
        before do
          create(:ci_variable, project: project, key: 'BL_TARGET_FILES', value: 'lib/')
        end

        it 'ignores the variable and scans the whole repository' do
          expect(fields.keys).not_to include("target_files")
        end
      end
    end

    context 'when the goal is a URL rather than a merge request IID' do
      let(:goal) { 'http://example.com/pipelines/1' }

      it 'omits target_files without logging' do
        expect(::Gitlab::AppJsonLogger).not_to receive(:info).with(hash_including(message: /target_files omitted/))

        expect(fields.keys).not_to include("target_files")
      end
    end
  end

  describe '.scan_dials' do
    it 'reads the scan dials from the project variables' do
      create(:ci_variable, project: project, key: 'BL_SCAN_EFFORT', value: 'high')

      expect(described_class.scan_dials(project: project)).to eq('scan_effort' => 'high')
    end

    it 'returns no dials without a project' do
      expect(described_class.scan_dials(project: nil)).to eq({})
    end
  end

  describe 'known_findings' do
    let_it_be(:user) { create(:user, developer_of: project) }
    let(:primary_branch) { 'feature' }

    subject(:fields) do
      described_class.call(
        runtime_context: Ai::DuoWorkflows::AdditionalContext::RuntimeContext.new(
          project: project, resource: nil, goal: goal, primary_branch: primary_branch, user: user
        )
      )
    end

    context 'when bl_security_known_findings is disabled for the project' do
      before do
        stub_feature_flags(bl_security_known_findings: false)
      end

      it 'does not build the known findings and leaves the field out' do
        expect(Ai::Catalog::FoundationalFlow::BlSecurity::KnownFindings).not_to receive(:new)

        expect(fields).not_to include("known_findings")
      end
    end

    context 'when bl_security_known_findings is enabled for another project only' do
      before do
        stub_feature_flags(bl_security_known_findings: create(:project))
      end

      it 'does not build the known findings' do
        expect(Ai::Catalog::FoundationalFlow::BlSecurity::KnownFindings).not_to receive(:new)

        expect(fields).not_to include("known_findings")
      end
    end

    it 'is added when there are previous findings' do
      expect_next_instance_of(Ai::Catalog::FoundationalFlow::BlSecurity::KnownFindings,
        project: project, user: user, target_files: nil) do |instance|
        expect(instance).to receive(:call).and_return('[]')
      end

      expect(fields).to include("known_findings" => '[]')
      expect(schema.valid?(fields)).to be(true), schema.validate(fields).to_a.inspect
    end

    context 'when the run checks out a merge request branch' do
      let(:goal) { '1' }

      it 'hands the target files to the filter' do
        allow(Ai::Catalog::FoundationalFlow::BlSecurity::TargetFiles).to receive(:for_goal).and_return(
          Ai::Catalog::FoundationalFlow::BlSecurity::TargetFiles::Result.new(%w[a.rb b.rb], nil, primary_branch)
        )

        expect_next_instance_of(Ai::Catalog::FoundationalFlow::BlSecurity::KnownFindings,
          project: project, user: user, target_files: "a.rb\nb.rb") do |instance|
          expect(instance).to receive(:call).and_return(nil)
        end

        fields
      end
    end

    context 'when the project has a previous finding' do
      let_it_be(:tracked_context) do
        create(:security_project_tracked_context, :default, project: project,
          context_name: project.default_branch_or_main)
      end

      let_it_be(:scanner) do
        create(:vulnerabilities_scanner, project: project,
          external_id: Ai::Catalog::FoundationalFlow::BlSecurity::Definition::SCANNER_EXTERNAL_ID)
      end

      let_it_be(:finding) do
        vulnerability = create(:vulnerability, :with_finding, project: project, tracked_context: tracked_context)
        read = Vulnerabilities::Read.find_by(vulnerability_id: vulnerability.id) ||
          create(:vulnerability_read, vulnerability: vulnerability, vulnerability_occurrence: vulnerability.finding,
            project: project)
        read.update!(scanner: scanner, tracked_context: tracked_context,
          vulnerability_occurrence: vulnerability.finding)
        vulnerability.finding.update!(location: { 'file' => 'app/a.rb' })
        create(:vulnerabilities_finding_signature, finding: vulnerability.finding, algorithm_type: :scope_offset,
          signature_sha: Digest::SHA1.digest('scope')) # rubocop:disable Fips/SHA1 -- Matches the stored signature digest
        vulnerability.finding
      end

      before do
        stub_licensed_features(security_dashboard: true, vulnerability_finding_signatures: true)
      end

      it 'sends the real known findings, valid against the schema', :aggregate_failures do
        entries = Gitlab::Json::SafeParser.parse(fields['known_findings'])

        expect(schema.valid?(fields)).to be(true), schema.validate(fields).to_a.inspect
        expect(entries).to contain_exactly(a_hash_including(
          'file' => 'app/a.rb',
          'signature_sha' => Digest::SHA1.hexdigest('scope') # rubocop:disable Fips/SHA1 -- Matches the stored signature digest
        ))
      end
    end

    context 'when the project is licensed, the user can read vulnerabilities and there are no findings' do
      before do
        stub_licensed_features(security_dashboard: true, vulnerability_finding_signatures: true)
      end

      it 'is left out' do
        expect(Ability.allowed?(user, :read_vulnerability, project)).to be(true)
        expect(fields.keys).to contain_exactly("scan_effort")
      end
    end
  end

  describe 'schema' do
    it 'accepts known_findings as a string' do
      expect(schema.valid?({ "scan_effort" => 'low', "known_findings" => '[]' })).to be(true)
    end

    it 'rejects known_findings that is not a string' do
      expect(schema.valid?({ "scan_effort" => 'low', "known_findings" => [] })).to be(false)
    end

    it 'rejects fields outside the category' do
      expect(schema.valid?({ "scan_effort" => 'low', "primary_branch" => 'main' })).to be(false)
    end

    it 'rejects an unknown scan_effort tier' do
      expect(schema.valid?({ "scan_effort" => 'maximum' })).to be(false)
    end

    it 'requires scan_effort' do
      expect(schema.valid?({ "target_files" => 'lib/' })).to be(false)
    end
  end
end
