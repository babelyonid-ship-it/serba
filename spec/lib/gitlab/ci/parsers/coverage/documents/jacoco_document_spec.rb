# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Ci::Parsers::Coverage::Documents::JacocoDocument,
  feature_category: :code_testing do
  let(:coverage_report) { Gitlab::Ci::Reports::CoverageReport.new }
  let(:modified_files) { %w[src/main/org/acme/AnotherResource.java src/main/org/acme/ExampleResource.java] }
  let(:worktree_paths) { nil }
  let(:xml) { File.read('spec/fixtures/jacoco/coverage.xml') }

  subject(:parse_report) do
    document = described_class.new(
      coverage_report,
      modified_files,
      worktree_paths: worktree_paths
    )

    Nokogiri::XML::SAX::Parser.new(document).parse(xml)
  end

  describe '#parse!' do
    it 'parses the file' do
      parse_report

      expect(coverage_report.files).to eq({
        "src/main/org/acme/AnotherResource.java" => { 9 => 0, 14 => 0 },
        "src/main/org/acme/ExampleResource.java" => { 9 => 3, 14 => 2 }
      })
    end

    context 'when the report format is invalid' do
      context 'when the xml syntax is invalid' do
        let(:xml) { File.read('spec/fixtures/jacoco/coverage-invalid-format.xml') }

        it 'returns an error' do
          expect { parse_report }.to raise_error(Gitlab::Ci::Parsers::Coverage::Jacoco::InvalidXMLError)
        end
      end

      context 'when the line does not contain the required info' do
        let(:xml) { File.read('spec/fixtures/jacoco/coverage-no-line-info.xml') }

        it 'returns an error' do
          expect { parse_report }.to raise_error(Gitlab::Ci::Parsers::Coverage::Jacoco::InvalidLineInformationError)
        end
      end
    end

    context 'when the merge request paths do not exist' do
      let(:modified_files) { %w[src/test/org/acme/ExampleResource.java] }

      it 'only adds data for the existing files' do
        parse_report

        expect(coverage_report.files).to eq({
          "src/test/org/acme/ExampleResource.java" => { 9 => 3, 14 => 2 }
        })
      end
    end

    context 'when parsing an aggregated report where group names match module root directories' do
      let(:modified_files) do
        %w[
          myapp-module1/src/main/java/org/acme/module1/ExampleResource.java
          myapp-module2/src/main/java/org/acme/module2/AnotherResource.java
        ]
      end

      let(:xml) { File.read('spec/fixtures/jacoco/coverage-aggregate.xml') }

      it 'parses coverage for all matching modules' do
        parse_report

        expect(coverage_report.files).to eq({
          "myapp-module1/src/main/java/org/acme/module1/ExampleResource.java" => { 9 => 3, 14 => 2 },
          "myapp-module2/src/main/java/org/acme/module2/AnotherResource.java" => { 9 => 0, 14 => 4 }
        })
      end
    end

    context 'when only one module file is modified in the merge request and worktree_paths is provided' do
      let(:modified_files) { %w[module2/src/main/java/com/acme/App.java] }
      let(:worktree_paths) do
        %w[
          module1/src/main/java/com/acme/App.java
          module2/src/main/java/com/acme/App.java
          README.md
        ]
      end

      let(:xml) do
        <<~XML
          <report name="multi-module">
            <group name="module1">
              <package name="com/acme">
                <sourcefile name="App.java">
                  <line nr="10" mi="0" ci="5" mb="0" cb="0" />
                </sourcefile>
              </package>
            </group>
            <group name="module2">
              <package name="com/acme">
                <sourcefile name="App.java">
                  <line nr="10" mi="2" ci="0" mb="0" cb="0" />
                </sourcefile>
              </package>
            </group>
          </report>
        XML
      end

      it 'skips coverage from the unmodified module instead of merging it into the modified module' do
        parse_report

        expect(coverage_report.files).to eq({
          "module2/src/main/java/com/acme/App.java" => { 10 => 0 }
        })
      end
    end

    context 'when groups are nested' do
      let(:modified_files) do
        %w[
          backend/auth/src/main/java/com/acme/App.java
          frontend/auth/src/main/java/com/acme/App.java
        ]
      end

      let(:xml) do
        <<~XML
          <report name="nested">
            <group name="backend">
              <group name="auth">
                <package name="com/acme">
                  <sourcefile name="App.java">
                    <line nr="7" mi="0" ci="4" mb="0" cb="0" />
                  </sourcefile>
                </package>
              </group>
            </group>
            <group name="frontend">
              <group name="auth">
                <package name="com/acme">
                  <sourcefile name="App.java">
                    <line nr="7" mi="3" ci="0" mb="0" cb="0" />
                  </sourcefile>
                </package>
              </group>
            </group>
          </report>
        XML
      end

      it 'tracks nested group names on the stack' do
        parse_report

        expect(coverage_report.files).to eq({
          "backend/auth/src/main/java/com/acme/App.java" => { 7 => 4 },
          "frontend/auth/src/main/java/com/acme/App.java" => { 7 => 0 }
        })
      end
    end

    context 'when a group contains a default package with an empty name' do
      let(:modified_files) do
        %w[
          module1/src/main/java/RootApp.java
          module1/src/main/java/com/acme/App.java
          module2/src/main/java/com/acme/App.java
        ]
      end

      let(:xml) do
        <<~XML
          <report name="default-package">
            <group name="module1">
              <package name="">
                <sourcefile name="RootApp.java">
                  <line nr="3" mi="0" ci="2" mb="0" cb="0" />
                </sourcefile>
              </package>
              <package name="com/acme">
                <sourcefile name="App.java">
                  <line nr="8" mi="0" ci="5" mb="0" cb="0" />
                </sourcefile>
              </package>
            </group>
            <group name="module2">
              <package name="com/acme">
                <sourcefile name="App.java">
                  <line nr="8" mi="1" ci="0" mb="0" cb="0" />
                </sourcefile>
              </package>
            </group>
          </report>
        XML
      end

      it 'keeps the group stack intact for subsequent packages' do
        parse_report

        expect(coverage_report.files).to eq({
          "module1/src/main/java/RootApp.java" => { 3 => 2 },
          "module1/src/main/java/com/acme/App.java" => { 8 => 5 },
          "module2/src/main/java/com/acme/App.java" => { 8 => 0 }
        })
      end
    end

    context 'when XML attributes use Windows backslashes' do
      let(:modified_files) { %w[module1/src/main/java/org/acme/ExampleResource.java] }
      let(:xml) do
        <<~XML
          <report name="windows-paths">
            <group name="module1">
              <package name="org\\acme">
                <sourcefile name="ExampleResource.java">
                  <line nr="5" mi="0" ci="2" mb="0" cb="0" />
                </sourcefile>
              </package>
            </group>
          </report>
        XML
      end

      it 'normalizes path separators and matches the file' do
        parse_report

        expect(coverage_report.files).to eq({
          "module1/src/main/java/org/acme/ExampleResource.java" => { 5 => 2 }
        })
      end
    end

    context 'when elements have missing or empty names or no lines' do
      let(:modified_files) { %w[module1/src/main/java/org/acme/ExampleResource.java] }
      let(:xml) do
        <<~XML
          <report name="edge-cases">
            <line nr="1" mi="0" ci="1" mb="0" cb="0" />
            <group>
              <package name="org/acme">
                <sourcefile>
                  <line nr="2" mi="0" ci="1" mb="0" cb="0" />
                </sourcefile>
                <sourcefile name="ExampleResource.java" />
              </package>
            </group>
          </report>
        XML
      end

      it 'ignores incomplete elements and files without line data' do
        parse_report

        expect(coverage_report.files).to be_empty
      end
    end

    context 'when a sourcefile contains duplicate line numbers' do
      let(:modified_files) { %w[module1/src/main/java/org/acme/ExampleResource.java] }
      let(:xml) do
        <<~XML
          <report name="duplicate-lines">
            <group name="module1">
              <package name="org/acme">
                <sourcefile name="ExampleResource.java">
                  <line nr="5" mi="0" ci="2" mb="0" cb="0" />
                  <line nr="5" mi="0" ci="3" mb="0" cb="0" />
                </sourcefile>
              </package>
            </group>
          </report>
        XML
      end

      it 'sums covered instructions for the line' do
        parse_report

        expect(coverage_report.files).to eq({
          "module1/src/main/java/org/acme/ExampleResource.java" => { 5 => 5 }
        })
      end
    end
  end
end
