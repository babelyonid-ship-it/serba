# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyManagement::SecurityUpdate::AdvisoryConverter, feature_category: :dependency_management do
  using RSpec::Parameterized::TableSyntax

  describe '.entries' do
    def row_for(range, purl_type = 'npm')
      PackageMetadata::API::AffectedPackage.new(purl_type: purl_type, package_name: 'dep', affected_range: range,
        distro_version: nil, solution_text: nil, advisory: nil)
    end

    def entries_for(*rows, &block)
      described_class.entries(rows, dependency_name: 'dep', &block)
    end

    it 'builds an entry from the affected range alone' do
      expect(entries_for(row_for('<1.2.6'))).to eq([{
        'dependency-name' => 'dep',
        'affected-versions' => ['<1.2.6'],
        'patched-versions' => [],
        'unaffected-versions' => []
      }])
    end

    it 'builds one entry per row, in the order of the rows' do
      expect(entries_for(row_for('<1.0.0'), row_for('>=2.0.0 <2.1.0')).pluck('affected-versions'))
        .to eq([['<1.0.0'], ['>=2.0.0, <2.1.0']])
    end

    context 'when converting a range per ecosystem' do
      where(:purl_type, :range, :expected) do
        'cargo'    | '<0.1.1||>=0.2.0 <0.2.1'        | ['<0.1.1', '>=0.2.0, <0.2.1']
        'npm'      | '>= 1.0.0 <1.2.3'               | ['>=1.0.0, <1.2.3']
        'gem'      | '>=7.0.0 <7.0.4'                | ['>=7.0.0, <7.0.4']
        'golang'   | '<v1.9.1'                       | ['<1.9.1']
        'composer' | '>=1.0,<2.0'                    | ['>=1.0,<2.0']
        'pypi'     | '>=5.1,<5.1.1||==1.1.5.post1'   | ['>=5.1,<5.1.1', '==1.1.5.post1']
        'maven'    | '(,1.2.3),[2.0,2.1.4)'          | ['(,1.2.3)', '[2.0,2.1.4)']
        'maven'    | '(1.0,2.0)'                     | ['(1.0,2.0)']
        'maven'    | '[3,3.0.0-CR2],[7,7.2.1]'       | ['[7,7.2.1]']
        'nuget'    | '(,1.10.2)'                     | ['<1.10.2']
        'nuget'    | '[1.0,2.0)'                     | ['>=1.0, <2.0']
        'nuget'    | '[1.0.0]'                       | ['=1.0.0']
      end

      with_them do
        it 'emits one Dependabot string per interval' do
          expect(entries_for(row_for(range, purl_type)).sole['affected-versions']).to eq(expected)
        end
      end
    end

    context 'when the row has no fixed version' do
      where(:case_name, :purl_type, :range) do
        'a range that covers every version'         | 'npm'   | '*'
        'a Maven range that covers every version'   | 'maven' | '(,)'
        'an npm range from the first version'       | 'npm'   | '>=0.0.0'
        'a Maven range from the first version'      | 'maven' | '[0,)'
        'an npm range with no upper bound'          | 'npm'   | '>=2.0.0'
        'a PyPI range with no upper bound'          | 'pypi'  | '>=2.0'
        'a NuGet range with no upper bound'         | 'nuget' | '[2.0,)'
        'an npm row with one interval for all'      | 'npm'   | '<1.0.0||*'
        'an open interval over the bounded one'     | 'npm'   | '<2.0.0||>=1.5.0'
        'an open interval where the bounded ends'   | 'gem'   | '<1.0.0||>=1.0.0'
        'an open chain through an overlap'          | 'npm'   | '<1.0.0||>=0.5.0 <2.0.0||>=1.5.0'
        'an open chain through adjacent intervals'  | 'npm'   | '<1.0.0||>=1.0.0 <2.0.0||>=1.5.0'
      end

      with_them do
        it 'leaves the row out and sends the rest' do
          expect { |block| entries_for(row_for(range, purl_type), row_for('<0.5'), &block) }.not_to yield_control
          expect(entries_for(row_for(range, purl_type), row_for('<0.5')).pluck('affected-versions')).to eq([['<0.5']])
        end
      end
    end

    context 'when only some intervals of a row have no upper bound' do
      where(:purl_type, :range, :expected) do
        'gem'   | '<1.0.0||>=2.0.0'      | ['<1.0.0']
        'maven' | '(,1.0),[2.0,)'        | ['(,1.0)']
        'pypi'  | '>=0.5,<1.0||>=2.0'    | ['>=0.5,<1.0']
        'npm'   | '<0.5||>=1.0 <1.5||>=1.2' | ['<0.5']
      end

      with_them do
        it 'sends the bounded intervals, so the updater still moves the installed version out of them' do
          expect(entries_for(row_for(range, purl_type)).sole['affected-versions']).to eq(expected)
        end
      end
    end

    context 'when a row cannot be sent' do
      where(:case_name, :purl_type, :range) do
        'a PyPI version that is not PEP 440'        | 'pypi'  | '<2023-01-24'
        'a non-PEP 440 row with an open interval'   | 'pypi'  | '<2023-01-24||>=3.0'
        'a Maven range with unbalanced brackets'    | 'maven' | '[1.0,2.0'
        'a NuGet range with unbalanced brackets'    | 'nuget' | '(,1.0]]'
        'an interval that holds no version'         | 'nuget' | '[1.7.5,1.7.5)'
        'a version the gem cannot parse'            | 'npm'   | '>=1.0.0 <unknown'
        'an ecosystem the gem does not support'     | 'conda' | '<1.0'
        'a PyPI range that excludes a version'      | 'pypi'  | '>=1.0,!=1.5,<2.0'
        'an npm range that excludes a version'      | 'npm'   | '>=1.0.0 !=1.5.0 <2.0.0'
        'a pessimistic gem constraint'              | 'gem'   | '~>1.0'
        'a PyPI row with one version not PEP 440'   | 'pypi'  | '<5.4||<2023-01-24'
      end

      with_them do
        it 'sends no entries for the package and yields the row' do
          unsendable = row_for(range, purl_type)

          expect { |block| entries_for(row_for('<0.5'), unsendable, &block) }.to yield_with_args([unsendable])
          expect(entries_for(row_for('<0.5'), unsendable)).to eq([])
        end
      end
    end
  end
end
