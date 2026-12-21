# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::FoundationalFlow::BlSecurity::KnownFindings, feature_category: :duo_agent_platform do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:user) { create(:user, developer_of: project) }
  let_it_be(:context) do
    create(:security_project_tracked_context, :default, project: project, context_name: project.default_branch_or_main)
  end

  let_it_be(:scanner) do
    create(:vulnerabilities_scanner, project: project, external_id: 'gitlab_bl_security_analyzer')
  end

  let(:target_files) { nil }
  let(:signatures_licensed) { true }

  subject(:known_findings) { described_class.new(project: project, user: user, target_files: target_files).call }

  def create_finding(
    file:, state: :detected, scanner: self.scanner, tracked_context: context, excerpt: 'x' * 600,
    raw_metadata: { 'id' => "id-#{file}", 'raw_source_code_extract' => excerpt }.to_json, **location)
    vulnerability = create(:vulnerability, :with_finding, project: project, state: state,
      tracked_context: tracked_context)
    read = Vulnerabilities::Read.find_by(vulnerability_id: vulnerability.id) ||
      create(:vulnerability_read, vulnerability: vulnerability, vulnerability_occurrence: vulnerability.finding,
        project: project, state: state)
    read.update!(scanner: scanner, tracked_context: tracked_context, vulnerability_occurrence: vulnerability.finding)
    vulnerability.finding.update!(
      name: "Finding in #{file}",
      location: { 'file' => file, **location.stringify_keys },
      raw_metadata: raw_metadata
    )
    vulnerability.finding
  end

  def serialized_size(value)
    envelope = Ai::DuoWorkflows::AdditionalContext::Envelope.wrap(
      category: 'agent_platform_bl_security_context', fields: { 'known_findings' => value }, version: 1)

    ::Gitlab::Json.dump([envelope]).bytesize
  end

  def escaped_size(value)
    serialized_size(value) - serialized_size('')
  end

  def parsed
    Gitlab::Json::SafeParser.parse(known_findings)
  end

  before do
    stub_licensed_features(security_dashboard: true, vulnerability_finding_signatures: signatures_licensed)
  end

  it 'is nil when the project has no previous findings' do
    expect(known_findings).to be_nil
  end

  context 'with findings' do
    let_it_be(:finding) { create_finding(file: 'app/a.rb', start_line: 7) }

    before_all do
      create(:vulnerabilities_finding_signature, finding: finding, algorithm_type: :hash)
      create(:vulnerabilities_finding_signature, finding: finding, algorithm_type: :scope_offset,
        signature_sha: Digest::SHA1.digest('scope')) # rubocop:disable Fips/SHA1 -- Matches the stored signature digest
    end

    it 'describes each finding, with the scope_offset signature as hex and a capped excerpt' do
      expect(parsed).to contain_exactly(a_hash_including(
        'file' => 'app/a.rb',
        'start_line' => 7,
        'cwe' => nil,
        'title' => 'Finding in app/a.rb',
        'severity' => 'high',
        'state' => 'detected',
        'id' => 'id-app/a.rb',
        'code_excerpt' => 'x' * 500,
        'signature_sha' => Digest::SHA1.hexdigest('scope') # rubocop:disable Fips/SHA1 -- Matches the stored signature digest
      ))
    end

    it 'sends the newest scope_offset signature when a finding has several' do
      newer = create_finding(file: 'app/two_signatures.rb')
      create(:vulnerabilities_finding_signature, finding: newer, algorithm_type: :scope_offset,
        signature_sha: Digest::SHA1.digest('older')) # rubocop:disable Fips/SHA1 -- Matches the stored signature digest
      create(:vulnerabilities_finding_signature, finding: newer, algorithm_type: :scope_offset,
        signature_sha: Digest::SHA1.digest('newer')) # rubocop:disable Fips/SHA1 -- Matches the stored signature digest

      entry = parsed.find { |e| e['file'] == 'app/two_signatures.rb' }

      expect(entry['signature_sha']).to eq(Digest::SHA1.hexdigest('newer')) # rubocop:disable Fips/SHA1 -- Matches the stored signature digest
    end

    it 'reports the digits of the CWE identifier' do
      cwe_finding = create_finding(file: 'app/cwe.rb')
      create(:vulnerabilities_finding_identifier, finding: cwe_finding, identifier: create(
        :vulnerabilities_identifier, project: project, external_type: 'cwe', external_id: 'CWE-79', name: 'CWE-79'
      ))

      entry = parsed.find { |e| e['file'] == 'app/cwe.rb' }

      expect(entry).to include('cwe' => '79', 'title' => 'Finding in app/cwe.rb', 'severity' => 'high')
    end

    it 'omits signature_sha for a finding without a scope_offset signature' do
      create_finding(file: 'app/b.rb')

      entry = parsed.find { |e| e['file'] == 'app/b.rb' }

      expect(entry).not_to have_key('signature_sha')
    end

    where(:state, :included) do
      :detected  | true
      :confirmed | true
      :dismissed | true
      :resolved  | false
    end

    with_them do
      it 'includes or excludes a finding by its state' do
        create_finding(file: 'app/stateful.rb', state: state)

        expect(parsed.pluck('file').include?('app/stateful.rb')).to eq(included)
      end
    end

    it 'does not add queries for more findings' do
      create_finding(file: 'app/dismissed_base.rb', state: :dismissed)
      known_findings
      call = -> { described_class.new(project: project, user: user, target_files: nil).call }
      count_queries = -> { ActiveRecord::QueryRecorder.new { call.call }.count }
      one_finding = count_queries.call

      2.times do |i|
        extra = create_finding(file: "app/n#{i}.rb", state: i.odd? ? :dismissed : :detected)
        create(:vulnerabilities_finding_signature, finding: extra, algorithm_type: :scope_offset)
        create(:vulnerabilities_finding_identifier, finding: extra, identifier: create(
          :vulnerabilities_identifier, project: project, external_type: 'cwe', external_id: "CWE-#{i + 1}",
          name: "CWE-#{i + 1}"
        ))
      end

      expect(count_queries.call).to eq(one_finding)
    end

    it 'ignores other scanners and other tracked contexts' do
      create_finding(file: 'app/other_scanner.rb', scanner: create(:vulnerabilities_scanner, project: project))
      create_finding(file: 'app/other_ref.rb',
        tracked_context: create(:security_project_tracked_context, :tracked, project: project))

      expect(parsed.pluck('file')).to eq(['app/a.rb'])
    end

    it 'ignores findings of a scanner with the same external id in another project' do
      other_scanner = create(:vulnerabilities_scanner, project: create(:project),
        external_id: 'gitlab_bl_security_analyzer')
      create_finding(file: 'app/other_project_scanner.rb', scanner: other_scanner)

      expect(parsed.pluck('file')).to eq(['app/a.rb'])
    end

    it 'leaves id and excerpt nil when the finding has no metadata' do
      create_finding(file: 'app/bare.rb', raw_metadata: '{}')

      entry = parsed.find { |e| e['file'] == 'app/bare.rb' }

      expect(entry).to include('id' => nil, 'code_excerpt' => nil)
    end

    it 'cuts a multibyte excerpt by characters' do
      create_finding(file: 'app/utf.rb', excerpt: "\u00e9" * 600)

      entry = parsed.find { |e| e['file'] == 'app/utf.rb' }

      expect(entry['code_excerpt']).to eq("\u00e9" * 500)
    end

    context 'when called again in the same request', :request_store do
      def call_for(caller, files)
        described_class.new(project: project, user: caller, target_files: files).call
      end

      def query_count(caller, files)
        ActiveRecord::QueryRecorder.new { call_for(caller, files) }.count
      end

      it 'runs no new queries for the same project, user and target files', :aggregate_failures do
        first = call_for(user, nil)

        expect(query_count(user, nil)).to eq(0)
        expect(call_for(user, nil)).to eq(first)
      end

      it 'runs queries again for other target files or users', :aggregate_failures do
        other_user = create(:user, developer_of: project)
        call_for(user, nil)

        expect(query_count(user, 'app/a.rb')).to be > 0
        expect(query_count(other_user, nil)).to be > 0
      end
    end

    context 'when scanning a merge request' do
      let(:target_files) { "app/a.rb\nlib/" }

      it 'keeps findings in the target files and directories only' do
        create_finding(file: 'lib/c.rb')
        create_finding(file: 'libx/a.rb')
        create_finding(file: 'app/untouched.rb')

        expect(parsed.pluck('file')).to contain_exactly('app/a.rb', 'lib/c.rb')
      end

      it 'keeps active and dismissed findings in the target files' do
        create_finding(file: 'lib/dismissed.rb', state: :dismissed)
        create_finding(file: 'app/untouched.rb', state: :dismissed)

        expect(parsed.pluck('file', 'state')).to eq([%w[app/a.rb detected], %w[lib/dismissed.rb dismissed]])
      end

      context 'with target files separated by commas, semicolons, whitespace and blank entries' do
        let(:target_files) { "app/a.rb,lib/c.rb; libx/d.rb \t,;\n " }

        it 'splits them all and ignores the blanks' do
          create_finding(file: 'lib/c.rb')
          create_finding(file: 'libx/d.rb')
          create_finding(file: 'app/untouched.rb')

          expect(parsed.pluck('file')).to contain_exactly('app/a.rb', 'lib/c.rb', 'libx/d.rb')
        end
      end

      context 'with only blank target files' do
        let(:target_files) { " ,;\n" }

        it 'treats them as no filter' do
          create_finding(file: 'app/untouched.rb')

          expect(parsed.pluck('file')).to contain_exactly('app/a.rb', 'app/untouched.rb')
        end
      end

      context 'with a directory written without a trailing slash' do
        let(:target_files) { 'lib' }

        it 'does not match the files below it, only an exact path or a trailing slash does' do
          create_finding(file: 'lib/c.rb')

          expect(known_findings).to be_nil
        end
      end

      context 'with findings stored with a leading ./ or /' do
        let(:target_files) { 'app/a.rb' }

        it 'matches them against a clean target' do
          create_finding(file: './app/a.rb')
          create_finding(file: '/app/a.rb')
          create_finding(file: 'app/other.rb')

          expect(parsed.pluck('file')).to contain_exactly('app/a.rb', './app/a.rb', '/app/a.rb')
        end
      end

      context 'with a target written with a leading /' do
        let(:target_files) { '/app/a.rb' }

        it 'matches a clean stored path' do
          expect(parsed.pluck('file')).to eq(['app/a.rb'])
        end
      end

      context 'with a directory target written with a leading ./' do
        let(:target_files) { './lib/' }

        it 'matches the files below it' do
          create_finding(file: 'lib/c.rb')

          expect(parsed.pluck('file')).to eq(['lib/c.rb'])
        end
      end

      context 'with paths written with a leading ./ or /' do
        let(:target_files) { './app/a.rb' }

        it 'matches them' do
          create_finding(file: '/lib/c.rb')

          expect(parsed.pluck('file')).to eq(['app/a.rb'])
        end
      end

      context 'when the newest rows fill the scan cap with files outside the target files' do
        before do
          stub_const("#{described_class}::MAX_SCANNED", 1)
          create_finding(file: 'app/newer.rb')
        end

        it 'filters after the cap and logs it' do
          expect(Gitlab::AppJsonLogger).to receive(:info)
            .with(hash_including(
              Labkit::Fields::GL_PROJECT_ID => project.id,
              Labkit::Fields::ADDITIONAL_DETAILS => 'scan_cap',
              'states' => described_class::ACTIVE_STATES, 'scanned' => 1))

          expect(known_findings).to be_nil
        end
      end

      context 'when exactly as many rows as the scan cap match' do
        let(:target_files) { 'app/' }

        before do
          stub_const("#{described_class}::MAX_SCANNED", 3)
          2.times { |i| create_finding(file: "app/extra#{i}.rb") }
        end

        it 'does not log the scan cap when nothing was cut' do
          allow(Gitlab::AppJsonLogger).to receive(:info)

          expect(parsed.size).to eq(3)
          expect(Gitlab::AppJsonLogger).not_to have_received(:info)
            .with(hash_including(Labkit::Fields::ADDITIONAL_DETAILS => 'scan_cap'))
        end

        it 'logs the scan cap when one more row exists' do
          create_finding(file: 'app/extra2.rb')

          expect(Gitlab::AppJsonLogger).to receive(:info)
            .with(hash_including(
              Labkit::Fields::ADDITIONAL_DETAILS => 'scan_cap',
              'states' => described_class::ACTIVE_STATES, 'scanned' => 3))

          expect(parsed.size).to eq(3)
        end
      end

      it 'loads signatures and identifiers only for the findings in the target files' do
        outside = create_finding(file: 'app/untouched.rb')
        create(:vulnerabilities_finding_signature, finding: outside, algorithm_type: :scope_offset)
        queries = ActiveRecord::QueryRecorder.new { known_findings }.log
        signature_queries = queries.grep(/FROM "vulnerability_finding_signatures"/)
          .map { |sql| sql.sub(%r{/\*.*}m, '') }

        expect(signature_queries).to contain_exactly(a_string_matching(/\b#{finding.id}\b/))
        expect(signature_queries.join).not_to match(/\b#{outside.id}\b/)
      end

      it 'loads full vulnerability_occurrences rows only for findings in the target files', :aggregate_failures do
        outside = create_finding(file: 'app/untouched.rb')
        queries = ActiveRecord::QueryRecorder.new { known_findings }.log
        occurrence_queries = queries.grep(/SELECT "vulnerability_occurrences"\.\* FROM "vulnerability_occurrences"/)
          .map { |sql| sql.sub(%r{/\*.*}m, '') }

        expect(occurrence_queries).to contain_exactly(a_string_matching(/\b#{finding.id}\b/))
        expect(occurrence_queries.join).not_to match(/\b#{outside.id}\b/)
      end
    end

    context 'when there are more findings than the cap' do
      before do
        stub_const("#{described_class}::MAX_FINDINGS", 1)
        create_finding(file: 'app/newer.rb')
      end

      it 'keeps the newest findings up to the cap and logs what it dropped' do
        expect(Gitlab::AppJsonLogger).to receive(:info)
          .with(hash_including(
            Labkit::Fields::GL_PROJECT_ID => project.id,
            Labkit::Fields::ADDITIONAL_DETAILS => 'finding_cap',
            'dropped_at_least' => 1))

        expect(parsed.pluck('file')).to eq(['app/newer.rb'])
      end
    end

    context 'when the active findings alone exceed the cap' do
      before do
        stub_const("#{described_class}::MAX_FINDINGS", 1)
        create_finding(file: 'app/newer.rb')
        create_finding(file: 'app/dismissed.rb', state: :dismissed)
      end

      it 'skips the dismissed query and keeps only active findings' do
        allow(::Security::VulnerabilityReadsFinder).to receive(:new).and_call_original
        expect(::Security::VulnerabilityReadsFinder).not_to receive(:new)
          .with(project, hash_including(state: %w[dismissed]))

        expect(parsed.pluck('file')).to eq(['app/newer.rb'])
      end
    end

    context 'when dismissed findings are newer than the active ones and exceed the cap' do
      before do
        stub_const("#{described_class}::MAX_FINDINGS", 2)
        create_finding(file: 'app/old_dismissed.rb', state: :dismissed)
        create_finding(file: 'app/new_dismissed.rb', state: :dismissed)
      end

      it 'keeps the active finding and fills the rest with the newest dismissed ones' do
        expect(Gitlab::AppJsonLogger).to receive(:info)
          .with(hash_including(Labkit::Fields::ADDITIONAL_DETAILS => 'finding_cap', 'dropped_at_least' => 1))

        expect(parsed.pluck('file')).to eq(%w[app/a.rb app/new_dismissed.rb])
      end
    end

    it 'sends the code excerpt of an active finding but not of a dismissed one' do
      create_finding(file: 'app/dismissed.rb', state: :dismissed)

      dismissed = parsed.find { |e| e['file'] == 'app/dismissed.rb' }

      expect(dismissed).to include('state' => 'dismissed', 'id' => 'id-app/dismissed.rb')
      expect(dismissed).not_to have_key('code_excerpt')
      expect(parsed.find { |e| e['file'] == 'app/a.rb' }).to include('code_excerpt' => 'x' * 500)
    end

    context 'when the JSON would be too large' do
      let(:excerpt) { "\u00e9" * 400 }

      before do
        create_finding(file: 'app/newer.rb', excerpt: excerpt)
      end

      it 'drops whole trailing entries to stay within the byte limit and logs it' do
        full_size = escaped_size(known_findings)
        stub_const("#{described_class}::MAX_ESCAPED_BYTES", full_size - 1)

        expect(Gitlab::AppJsonLogger).to receive(:info)
          .with(hash_including(
            Labkit::Fields::GL_PROJECT_ID => project.id,
            Labkit::Fields::ADDITIONAL_DETAILS => 'size_cap', 'dropped' => 1))

        trimmed = described_class.new(project: project, user: user, target_files: nil).call

        expect(escaped_size(trimmed)).to be <= full_size - 1
        expect(Gitlab::Json::SafeParser.parse(trimmed).pluck('file')).to eq(['app/newer.rb'])
      end

      it 'counts the bytes after the value is JSON-escaped into the job variable' do
        quoted = "\"quoted\"\n<tag>\n" * 25
        6.times { |i| create_finding(file: "app/quoted#{i}.rb", excerpt: quoted) }
        full = known_findings
        stub_const("#{described_class}::MAX_ESCAPED_BYTES", full.bytesize)

        expect(Gitlab::AppJsonLogger).to receive(:info)
          .with(hash_including(Labkit::Fields::ADDITIONAL_DETAILS => 'size_cap'))

        trimmed = described_class.new(project: project, user: user, target_files: nil).call

        expect(escaped_size(full)).to be > full.bytesize
        expect(escaped_size(trimmed)).to be <= full.bytesize
      end

      it 'keeps every entry when the escaped size equals the limit exactly' do
        full = known_findings
        stub_const("#{described_class}::MAX_ESCAPED_BYTES", escaped_size(full))

        expect(Gitlab::AppJsonLogger).not_to receive(:info)

        expect(described_class.new(project: project, user: user, target_files: nil).call).to eq(full)
      end

      it 'drops dismissed entries before active ones' do
        create_finding(file: 'app/dismissed.rb', state: :dismissed)
        call = -> { described_class.new(project: project, user: user, target_files: nil).call }
        stub_const("#{described_class}::MAX_ESCAPED_BYTES", escaped_size(call.call) - 1)

        expect(Gitlab::AppJsonLogger).to receive(:info)
          .with(hash_including(Labkit::Fields::ADDITIONAL_DETAILS => 'size_cap', 'dropped' => 1))

        expect(Gitlab::Json::SafeParser.parse(call.call).pluck('file')).to eq(%w[app/newer.rb app/a.rb])
      end
    end

    context 'with enough escaped findings to exceed the size limit' do
      let(:excerpt) { "\"\n" * 250 }
      let(:created) { 5 }

      before do
        stub_const("#{described_class}::MAX_ESCAPED_BYTES", 5.kilobytes)
        created.times { |i| create_finding(file: "app/quoted#{i}.rb", excerpt: excerpt) }
      end

      it 'keeps the escaped output within the limit and drops the rest', :aggregate_failures do
        expect(escaped_size(known_findings)).to be <= described_class::MAX_ESCAPED_BYTES
        expect(parsed).not_to be_empty
        expect(parsed.size).to be < created + 1
      end
    end

    context 'when the target files take up part of the size limit' do
      let(:paths) { Array.new(10) { |i| "#{'d' * 100}/#{format('%08d', i)}.rb" } }
      let(:target_files) { paths.join("\n") }
      let(:target_files_size) { ::Gitlab::Json.dump(::Gitlab::Json.dump(target_files)).bytesize }

      before do
        stub_const("#{described_class}::MAX_ESCAPED_BYTES", 4.kilobytes)
        paths.first(6).each { |path| create_finding(file: path) }
      end

      it 'drops entries to keep both within the limit' do
        expect(Gitlab::AppJsonLogger).to receive(:info)
          .with(hash_including(Labkit::Fields::ADDITIONAL_DETAILS => 'size_cap', 'dropped' => a_value > 0))

        expect(escaped_size(known_findings) + target_files_size).to be <= described_class::MAX_ESCAPED_BYTES
        expect(parsed).not_to be_empty
      end

      context 'when the target files alone fill the limit' do
        let(:paths) { Array.new(20) { |i| "#{'d' * 280}/#{format('%08d', i)}.rb" } }

        it 'returns nil and logs the size cap' do
          expect(target_files_size).to be > described_class::MAX_ESCAPED_BYTES
          expect(Gitlab::AppJsonLogger).to receive(:info)
            .with(hash_including(Labkit::Fields::ADDITIONAL_DETAILS => 'size_cap')).and_call_original

          expect(known_findings).to be_nil
        end
      end
    end

    context 'when the license has no finding signatures' do
      let(:signatures_licensed) { false }

      it 'returns nil without logging a skip' do
        expect(Gitlab::AppJsonLogger).not_to receive(:info)

        expect(known_findings).to be_nil
      end

      context 'when there is no user' do
        let(:user) { nil }

        it 'returns nil without logging a skip' do
          expect(Gitlab::AppJsonLogger).not_to receive(:info)

          expect(known_findings).to be_nil
        end
      end
    end

    context 'when the user cannot read vulnerabilities' do
      let_it_be(:user) { create(:user, guest_of: project) }

      it 'returns nil and logs why it was skipped' do
        expect(Gitlab::AppJsonLogger).to receive(:info).with(hash_including(
          Labkit::Fields::LOG_MESSAGE => 'Business logic security scan known_findings skipped',
          Labkit::Fields::GL_PROJECT_ID => project.id, Labkit::Fields::ADDITIONAL_DETAILS => 'no_read_access',
          Labkit::Fields::CLASS_NAME => described_class.name))

        expect(known_findings).to be_nil
      end
    end

    context 'when the user is an autonomous service account' do
      let_it_be(:user) do
        create(:service_account, developer_of: project, provisioned_by_project: project,
          composite_identity_enforced: false)
      end

      it 'reads the findings' do
        expect(parsed.pluck('file')).to eq(['app/a.rb'])
      end

      context 'with Reporter access' do
        let_it_be(:user) do
          create(:service_account, reporter_of: project, provisioned_by_project: project,
            composite_identity_enforced: false)
        end

        it 'returns nil and logs why it was skipped' do
          expect(Gitlab::AppJsonLogger).to receive(:info).with(hash_including(
            Labkit::Fields::LOG_MESSAGE => 'Business logic security scan known_findings skipped',
            Labkit::Fields::GL_PROJECT_ID => project.id, Labkit::Fields::ADDITIONAL_DETAILS => 'no_read_access',
            Labkit::Fields::CLASS_NAME => described_class.name))

          expect(known_findings).to be_nil
        end
      end
    end

    context 'when the project has no default branch tracked context' do
      let_it_be(:project) { create(:project, :repository) }
      let_it_be(:user) { create(:user, developer_of: project) }

      before_all do
        create_finding(file: 'app/other_ref.rb',
          tracked_context: create(:security_project_tracked_context, :tracked, project: project))
      end

      it 'returns nil without an error' do
        expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

        expect(known_findings).to be_nil
      end
    end

    context 'when the project has no business logic security scanner' do
      before do
        project.vulnerability_scanners.where(external_id: 'gitlab_bl_security_analyzer').delete_all
        create(:vulnerabilities_scanner, project: create(:project), external_id: 'gitlab_bl_security_analyzer')
      end

      it 'returns nil without querying findings' do
        expect(Security::VulnerabilityReadsFinder).not_to receive(:new)

        expect(known_findings).to be_nil
      end
    end

    context 'when there is no user' do
      let(:user) { nil }

      it 'returns nil without checking permissions and logs why it was skipped' do
        expect(Ability).not_to receive(:allowed?)
        expect(Gitlab::AppJsonLogger).to receive(:info).with(hash_including(
          Labkit::Fields::LOG_MESSAGE => 'Business logic security scan known_findings skipped',
          Labkit::Fields::GL_PROJECT_ID => project.id, Labkit::Fields::ADDITIONAL_DETAILS => 'no_user',
          Labkit::Fields::CLASS_NAME => described_class.name))
        expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

        expect(known_findings).to be_nil
      end
    end

    context 'when building fails' do
      before do
        allow(Security::VulnerabilityReadsFinder).to receive(:new).and_raise(StandardError, 'boom')
      end

      it 'tracks the error and returns nil' do
        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(an_instance_of(StandardError),
          project_id: project.id)

        expect(known_findings).to be_nil
      end
    end
  end
end
