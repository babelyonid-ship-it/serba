# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Packages::Swift::PackageFinder, feature_category: :package_registry do
  let_it_be(:project) { create(:project) }
  let_it_be(:other_project) { create(:project) }

  let_it_be(:package_v1) do
    create(:swift_package, :with_metadatum, project: project, name: 'mona.LinkedList', version: '1.0.0')
  end

  let_it_be(:package_v2) do
    create(:swift_package, :with_metadatum, project: project, name: 'mona.LinkedList', version: '1.2.0')
  end

  subject(:finder) { described_class.new(project, scope: 'mona', name: 'LinkedList') }

  it 'returns the releases for the identifier, highest version first', :aggregate_failures do
    releases = finder.execute.to_a

    expect(releases).to match_array([package_v1, package_v2])
    expect(releases.map(&:version)).to eq(%w[1.2.0 1.0.0])
  end

  context 'with versions that a string sort would order wrongly' do
    before_all do
      create(:swift_package, :with_metadatum, project: project, name: 'mona.LinkedList', version: '1.9.0')
      create(:swift_package, :with_metadatum, project: project, name: 'mona.LinkedList', version: '1.10.0')
      create(:swift_package, :with_metadatum, project: project, name: 'mona.LinkedList', version: '2.0.0-beta')
    end

    it 'orders the releases by semantic version precedence' do
      versions = finder.execute.map(&:version)

      expect(versions).to eq(%w[2.0.0-beta 1.10.0 1.9.0 1.2.0 1.0.0])
    end
  end

  it 'ignores packages belonging to another project' do
    create(:swift_package, :with_metadatum, project: other_project, name: 'mona.LinkedList', version: '9.0.0')

    expect(finder.execute.to_a).to match_array([package_v2, package_v1])
  end

  it 'ignores packages that are not installable' do
    create(:swift_package, :pending_destruction, :with_metadatum,
      project: project, name: 'mona.LinkedList', version: '2.0.0')

    expect(finder.execute.to_a).to match_array([package_v2, package_v1])
  end

  it 'is empty when the identifier does not match' do
    expect(described_class.new(project, scope: 'mona', name: 'Missing').execute).to be_empty
  end

  context 'when a package has more releases than the cap' do
    before do
      stub_const("#{described_class}::MAX_VERSIONS", 1)
    end

    it 'loads only the most recently published releases' do
      # package_v2 was created after package_v1, so it is the most recent.
      expect(finder.execute.map(&:version)).to eq(%w[1.2.0])
    end
  end
end
