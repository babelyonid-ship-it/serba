# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyManagement::SecurityUpdate::JobBuilder, feature_category: :dependency_management do
  let_it_be(:namespace) { create(:namespace, path: 'my-group') }
  let_it_be(:project) { create(:project, path: 'my-project', namespace: namespace) }

  let(:sbom_component) { create(:sbom_component, purl_type: 'gem', name: 'rails') }

  let(:sbom_occurrence) do
    create(:sbom_occurrence,
      project: project,
      package_manager: 'bundler',
      input_file_path: 'Gemfile',
      component: sbom_component
    ).tap { |o| o.component_version&.update!(version: '6.0.0') }
  end

  let(:vulnerability) do
    create(:vulnerability, :with_finding, :detected, project: project, report_type: :dependency_scanning)
  end

  let(:request) do
    DependencyManagement::SecurityUpdate::Request.new(
      sbom_occurrence: sbom_occurrence,
      vulnerability: vulnerability
    )
  end

  let(:auto_remediation_configuration) { {} }
  let(:credentials) { [] }

  subject(:builder) do
    described_class.new(
      request: request,
      project: project,
      auto_remediation_configuration: auto_remediation_configuration,
      credentials: credentials
    )
  end

  describe '#build' do
    it 'returns the expected job configuration hash' do
      expect(builder.build).to eq(
        'package-manager' => 'bundler',
        'source' => { 'repo' => 'my-group/my-project', 'directories' => ['/'] },
        'dependencies' => ['rails']
      )
    end

    context 'when a cooldown is configured' do
      let(:auto_remediation_configuration) { { cooldown: 7 } }

      it 'sets the default-days cooldown' do
        expect(builder.build['cooldown']).to eq('default-days' => 7)
      end
    end

    context 'when registry credentials are configured' do
      let(:credentials) do
        [{ 'type' => 'npm_registry', 'registry' => 'npm.example.com', 'token' => '${DS_AUTO_REMEDIATION_NPM_TOKEN}' }]
      end

      it 'passes them through with the placeholder unresolved' do
        expect(builder.build['credentials']).to eq(credentials)
      end
    end

    context 'when no registry credentials are configured' do
      it 'omits the credentials key' do
        expect(builder.build).not_to have_key('credentials')
      end
    end

    context 'when no cooldown is configured' do
      it 'omits the cooldown key' do
        expect(builder.build).not_to have_key('cooldown')
      end
    end

    context 'when mapping the upgrade policy to ignore-conditions' do
      using RSpec::Parameterized::TableSyntax

      context 'when the policy blocks certain update types' do
        where(:upgrade_policy, :expected_update_types) do
          'patch' | %w[version-update:semver-minor version-update:semver-major]
          'minor' | %w[version-update:semver-major]
        end

        with_them do
          let(:auto_remediation_configuration) { { upgrade_policy: upgrade_policy } }

          it 'sets the expected ignore-conditions' do
            expect(builder.build['ignore-conditions']).to eq(
              [{ 'dependency-name' => '*', 'update-types' => expected_update_types }]
            )
          end
        end
      end

      context 'when the policy does not block any update types' do
        where(:upgrade_policy) do
          ['major', nil]
        end

        with_them do
          let(:auto_remediation_configuration) { { upgrade_policy: upgrade_policy } }

          it 'omits the ignore-conditions key' do
            expect(builder.build).not_to have_key('ignore-conditions')
          end
        end
      end
    end

    context 'when filepath is in a subdirectory' do
      before do
        sbom_occurrence.update!(input_file_path: 'apps/backend/Gemfile')
      end

      it 'extracts the directory from the filepath' do
        expect(builder.build['source']['directories']).to eq(['/apps/backend'])
      end
    end

    context 'when filepath is blank' do
      before do
        sbom_occurrence.update!(input_file_path: nil)
      end

      it 'defaults to root directory' do
        expect(builder.build['source']['directories']).to eq(['/'])
      end
    end

    context 'when mapping the package manager to an orchestrator ecosystem' do
      using RSpec::Parameterized::TableSyntax

      where(:package_manager, :input_file_path, :expected_ecosystem) do
        'bundler'    | 'Gemfile'            | 'bundler'
        'maven'      | 'pom.xml'            | 'maven'
        'gradle'     | 'build.gradle'       | 'gradle'
        'pip'        | 'requirements.txt'   | 'python'
        'pipenv'     | 'Pipfile'            | 'python'
        'poetry'     | 'pyproject.toml'     | 'python'
        'setuptools' | 'setup.py'           | 'python'
        'uv'         | 'uv.lock'            | 'uv'
        'npm'        | 'package.json'       | 'npm_and_yarn'
        'yarn'       | 'yarn.lock'          | 'npm_and_yarn'
        'pnpm'       | 'pnpm-lock.yaml'     | 'npm_and_yarn'
        'bun'        | 'bun.lock'           | 'bun'
        'go'         | 'go.mod'             | 'go_modules'
        'cargo'      | 'Cargo.toml'         | 'cargo'
        'nuget'      | 'packages.lock.json' | 'nuget'
        'pub'        | 'pubspec.lock'       | 'pub'
        'swift'      | 'Package.resolved'   | 'swift'
      end

      with_them do
        before do
          sbom_occurrence.update!(package_manager: package_manager, input_file_path: input_file_path)
        end

        it 'sets the expected package-manager' do
          expect(builder.build['package-manager']).to eq(expected_ecosystem)
        end
      end
    end

    context 'when translating a Maven or Gradle component name' do
      using RSpec::Parameterized::TableSyntax

      where(:package_manager, :component_name, :expected_dependency) do
        'maven'  | 'org.apache.logging.log4j/log4j-core' | 'org.apache.logging.log4j:log4j-core'
        'gradle' | 'org.apache.logging.log4j/log4j-core' | 'org.apache.logging.log4j:log4j-core'
        'maven'  | 'com.google.guava/guava'              | 'com.google.guava:guava'
        'gradle' | 'com.google.guava/guava'              | 'com.google.guava:guava'
        'maven'  | 'standalone-artifact'                 | 'standalone-artifact'
      end

      with_them do
        before do
          sbom_component.update!(name: component_name, purl_type: 'maven')
          sbom_occurrence.update!(package_manager: package_manager)
        end

        it 'converts the namespace/name boundary to a colon, leaving names without one unchanged' do
          expect(builder.build['dependencies']).to eq([expected_dependency])
        end
      end
    end

    context 'with a batch request' do
      def batch_of(*names, package_manager: 'bundler', purl_type: 'gem', input_file_path: 'Gemfile', reload: false)
        requests = names.map do |name|
          occurrence = create(:sbom_occurrence, project: project, package_manager: package_manager,
            input_file_path: input_file_path, component: create(:sbom_component, purl_type: purl_type, name: name))
          occurrence = Sbom::Occurrence.find(occurrence.id) if reload

          DependencyManagement::SecurityUpdate::Request.new(sbom_occurrence: occurrence, vulnerability: vulnerability)
        end

        DependencyManagement::SecurityUpdate::BatchRequest.new(requests: requests)
      end

      it 'sends every name' do
        builder = described_class.new(request: batch_of('rails', 'rack'), project: project)

        expect(builder.build['dependencies']).to eq(%w[rails rack])
      end

      it 'keeps the lockfile directory' do
        builder = described_class.new(request: batch_of('rails', 'rack', input_file_path: 'api/Gemfile'),
          project: project)

        expect(builder.build['source']['directories']).to eq(['/api'])
      end

      it 'ignores only each version a maintainer closed when the job sends advisories' do
        create(:pm_affected_package, purl_type: :gem, package_name: 'rack', affected_range: '<2.2.8')
        builder = described_class.new(request: batch_of('rails', 'rack'), project: project,
          auto_remediation_configuration: { upgrade_policy: 'minor' },
          dismissed_versions: [%w[rack 2.2.0], %w[rack 2.1.0]])

        expect(builder.build['ignore-conditions']).to eq([
          { 'dependency-name' => '*', 'update-types' => %w[version-update:semver-major] },
          { 'dependency-name' => 'rack', 'version-requirement' => '= 2.2.0' },
          { 'dependency-name' => 'rack', 'version-requirement' => '= 2.1.0' }
        ])
      end

      it 'ignores a closed Maven version by its group:artifact name' do
        request = batch_of('org.yaml/snakeyaml', package_manager: 'maven', purl_type: 'maven',
          input_file_path: 'pom.xml')
        builder = described_class.new(request: request, project: project,
          dismissed_versions: [%w[org.yaml/snakeyaml 2.0]])

        expect(builder.build['ignore-conditions'])
          .to eq([{ 'dependency-name' => 'org.yaml:snakeyaml', 'version-requirement' => '<= 2.0' }])
      end

      it 'ignores every version up to the closed one for a dependency without advisories of its own' do
        create(:pm_affected_package, purl_type: :gem, package_name: 'rails', affected_range: '<6.1.7')
        builder = described_class.new(request: batch_of('rails', 'rack'), project: project,
          dismissed_versions: [%w[rails 6.1.8], %w[rack 2.2.0]])

        expect(builder.build['ignore-conditions']).to eq([
          { 'dependency-name' => 'rails', 'version-requirement' => '= 6.1.8' },
          { 'dependency-name' => 'rack', 'version-requirement' => '<= 2.2.0' }
        ])
      end

      context 'when the job sends no advisories' do
        using RSpec::Parameterized::TableSyntax

        where(:advisories_enabled, :package_manager, :purl_type, :input_file_path) do
          false | 'bundler' | 'gem' | 'Gemfile'
          true  | 'bundler' | 'gem' | 'Gemfile'
          true  | 'pub'     | 'pub' | 'pubspec.lock'
        end

        with_them do
          before do
            stub_feature_flags(dependency_management_security_advisories: advisories_enabled)
          end

          it 'ignores every version up to the one a maintainer closed' do
            request = batch_of('http', package_manager: package_manager, purl_type: purl_type,
              input_file_path: input_file_path)
            builder = described_class.new(request: request, project: project, dismissed_versions: [%w[http 1.2.3]])

            expect(builder.build['ignore-conditions'])
              .to eq([{ 'dependency-name' => 'http', 'version-requirement' => '<= 1.2.3' }])
          end
        end
      end

      it 'converts every Maven name to group:artifact' do
        request = batch_of('commons-io/commons-io', 'org.yaml/snakeyaml', package_manager: 'maven',
          purl_type: 'maven', input_file_path: 'pom.xml')

        expect(described_class.new(request: request, project: project).build['dependencies'])
          .to eq(%w[commons-io:commons-io org.yaml:snakeyaml])
      end

      context 'with security advisories' do
        before do
          create(:pm_affected_package, purl_type: :gem, package_name: 'rails', affected_range: '<6.1.7')
          create(:pm_affected_package, purl_type: :gem, package_name: 'rack', affected_range: '<2.2.8')
        end

        it 'sends the advisories of every dependency in the batch' do
          advisories = described_class.new(request: batch_of('rails', 'rack', 'puma'), project: project)
            .build['security-advisories']

          expect(advisories.map { |a| a.values_at('dependency-name', 'affected-versions') })
            .to match_array([['rails', ['<6.1.7']], ['rack', ['<2.2.8']]])
        end

        it 'still sends the advisories of the other dependencies when one package has a range it cannot send' do
          create(:pm_affected_package, purl_type: :gem, package_name: 'rails', affected_range: '<unknown')

          advisories = described_class.new(request: batch_of('rails', 'rack'), project: project)
            .build['security-advisories']

          expect(advisories.map { |a| a.values_at('dependency-name', 'affected-versions') })
            .to eq([['rack', ['<2.2.8']]])
        end

        it 'sends the advisories of a package once when two occurrences share it' do
          requests = Array.new(2) do
            occurrence = create(:sbom_occurrence, project: project, package_manager: 'bundler',
              input_file_path: 'Gemfile', component: sbom_component)

            DependencyManagement::SecurityUpdate::Request.new(sbom_occurrence: occurrence, vulnerability: vulnerability)
          end
          request = DependencyManagement::SecurityUpdate::BatchRequest.new(requests: requests)

          advisories = described_class.new(request: request, project: project).build['security-advisories']

          expect(advisories.pluck('dependency-name')).to eq(['rails'])
        end

        it 'does not query the advisories once per dependency' do
          create(:pm_affected_package, purl_type: :gem, package_name: 'nokogiri', affected_range: '<1.16.5')
          single = batch_of('nokogiri', reload: true)
          control = ActiveRecord::QueryRecorder.new { described_class.new(request: single, project: project).build }
          request = batch_of('rails', 'rack', 'puma', reload: true)

          expect { described_class.new(request: request, project: project).build }.not_to exceed_query_limit(control)
        end
      end
    end

    context 'with security advisories' do
      def advisory(range, purl_type: :gem, package_name: 'rails')
        create(:pm_affected_package, purl_type: purl_type, package_name: package_name, affected_range: range)
      end

      def advisory_entry(name, affected_versions)
        {
          'dependency-name' => name, 'affected-versions' => affected_versions,
          'patched-versions' => [], 'unaffected-versions' => []
        }
      end

      it 'sends every advisory for the package in the order of its rows' do
        advisory('>=7.0.0 <7.0.4')
        advisory('<6.1.7')
        advisory('<2.2.8', package_name: 'rack')
        advisory('<1.0.0', purl_type: :npm)

        expect(builder.build['security-advisories']).to eq([
          advisory_entry('rails', ['>=7.0.0, <7.0.4']),
          advisory_entry('rails', ['<6.1.7'])
        ])
      end

      it 'keeps the rest of the job' do
        advisory('<6.1.7')

        expect(builder.build).to include(
          'package-manager' => 'bundler',
          'source' => { 'repo' => 'my-group/my-project', 'directories' => ['/'] },
          'dependencies' => ['rails']
        )
      end

      it 'omits the key when the package has no advisory rows' do
        advisory('<2.2.8', package_name: 'rack')

        expect(builder.build).not_to have_key('security-advisories')
      end

      it 'omits the key when no row converts' do
        advisory('<unknown')

        expect(builder.build).not_to have_key('security-advisories')
      end

      it 'sends no advisories for the package when one of its ranges cannot be sent' do
        advisory('<6.1.7')
        advisory('<unknown')

        expect(builder.build).not_to have_key('security-advisories')
      end

      it 'leaves out an advisory with no fixed version and sends the rest' do
        advisory('<6.1.7')
        advisory('>=7.0.0')

        expect(builder.build['security-advisories']).to eq([advisory_entry('rails', ['<6.1.7'])])
      end

      it 'sends a row whose fix an open-ended row of another advisory still covers' do
        advisory('>=1.0.0 <2.0.0')
        advisory('>=1.5.0')

        expect(builder.build['security-advisories']).to eq([advisory_entry('rails', ['>=1.0.0, <2.0.0'])])
      end

      context 'when the advisory lookup times out' do
        before do
          allow(PackageMetadata::API).to receive(:each_affected_package_batch).and_raise(ActiveRecord::QueryAborted)
          allow(Gitlab::ErrorTracking).to receive(:track_exception)
        end

        it 'builds the job without advisories and tracks the error', :aggregate_failures do
          job = builder.build

          expect(job).to include('dependencies' => ['rails'])
          expect(job).not_to have_key('security-advisories')
          expect(Gitlab::ErrorTracking).to have_received(:track_exception)
            .with(an_instance_of(ActiveRecord::QueryAborted), hash_including(project_id: project.id))
        end
      end

      it 'logs the package once with every range it cannot send' do
        first = advisory('<unknown')
        second = advisory('>=1.0 <later')
        allow(Gitlab::AppLogger).to receive(:warn)

        builder.build

        expect(Gitlab::AppLogger).to have_received(:warn).once.with(
          Labkit::Fields::CLASS_NAME => described_class.name,
          'message' => 'DependencyManagement: sending no advisories for a package with a range that cannot be sent',
          Labkit::Fields::GL_PROJECT_ID => project.id,
          'purl_type' => 'gem',
          'package_name' => 'rails',
          'unsent_advisories' => match_array([
            { advisory_xid: first.advisory.advisory_xid, affected_range: '<unknown' },
            { advisory_xid: second.advisory.advisory_xid, affected_range: '>=1.0 <later' }
          ])
        )
      end

      context 'with an ecosystem no end-to-end run has covered' do
        using RSpec::Parameterized::TableSyntax

        where(:package_manager, :purl_type, :component_name, :range) do
          'gradle' | 'maven' | 'org.apache.logging.log4j/log4j-core' | '(,2.17.1)'
          'nuget'  | 'nuget' | 'newtonsoft.json'                     | '(,13.0.1)'
          'pub'    | 'pub'   | 'http'                                | '<1.0.0'
          'swift'  | 'swift' | 'github.com/apple/swift-log'          | '<1.0.0'
        end

        with_them do
          before do
            sbom_component.update!(name: component_name, purl_type: purl_type)
            sbom_occurrence.update!(component_name: component_name, package_manager: package_manager)
            advisory(range, purl_type: purl_type, package_name: component_name)
          end

          it 'sends no advisories' do
            expect(builder.build).not_to have_key('security-advisories')
          end
        end
      end

      context 'with a Maven occurrence' do
        before do
          sbom_component.update!(name: 'org.apache.logging.log4j/log4j-core', purl_type: 'maven')
          sbom_occurrence.update!(component_name: 'org.apache.logging.log4j/log4j-core', package_manager: 'maven',
            input_file_path: 'pom.xml')
          advisory('[2.0,2.17.1)', purl_type: :maven, package_name: 'org.apache.logging.log4j/log4j-core')
        end

        it 'names the dependency as the updater does' do
          expect(builder.build).to include(
            'dependencies' => ['org.apache.logging.log4j:log4j-core'],
            'security-advisories' => [advisory_entry('org.apache.logging.log4j:log4j-core', ['[2.0,2.17.1)'])]
          )
        end

        it 'sends no advisories for the package when a range has unbalanced brackets' do
          advisory('[2.0,2.3', purl_type: :maven, package_name: 'org.apache.logging.log4j/log4j-core')

          expect(builder.build).to include('dependencies' => ['org.apache.logging.log4j:log4j-core'])
          expect(builder.build).not_to have_key('security-advisories')
        end
      end

      context 'with a PyPI occurrence' do
        before do
          sbom_component.update!(name: 'PyYAML', purl_type: 'pypi')
          sbom_occurrence.update!(component_name: 'PyYAML', package_manager: 'pip', input_file_path: 'requirements.txt')
        end

        it 'finds the rows stored under the normalised name' do
          advisory('<5.4', purl_type: :pypi, package_name: 'pyyaml')

          expect(builder.build['security-advisories']).to eq([advisory_entry('PyYAML', ['<5.4'])])
        end

        it 'sends no advisories for the package when a version is not PEP 440, and keeps the rest of the job' do
          advisory('<5.4', purl_type: :pypi, package_name: 'pyyaml')
          advisory('<2023-01-24', purl_type: :pypi, package_name: 'pyyaml')

          expect(builder.build).to include('dependencies' => ['PyYAML'])
          expect(builder.build).not_to have_key('security-advisories')
        end
      end

      context 'when the feature flag is disabled' do
        before do
          stub_feature_flags(dependency_management_security_advisories: false)
        end

        it 'builds the job without advisories' do
          advisory('<6.1.7')

          expect(builder.build).to eq(
            'package-manager' => 'bundler',
            'source' => { 'repo' => 'my-group/my-project', 'directories' => ['/'] },
            'dependencies' => ['rails']
          )
        end
      end
    end
  end

  describe '#to_json' do
    it 'returns valid JSON that matches the build hash' do
      parsed = ::Gitlab::Json.safe_parse(builder.to_json)

      expect(parsed).to eq(builder.build)
    end
  end
end
