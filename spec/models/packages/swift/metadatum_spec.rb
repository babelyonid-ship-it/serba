# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Packages::Swift::Metadatum, feature_category: :package_registry do
  describe 'associations' do
    it { is_expected.to belong_to(:package).inverse_of(:swift_metadatum).class_name('Packages::Swift::Package') }
    it { is_expected.to belong_to(:project) }
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:package) }
    it { is_expected.to validate_presence_of(:identifier) }
    it { is_expected.to validate_length_of(:identifier).is_at_most(255) }
    it { is_expected.to validate_presence_of(:version) }
    it { is_expected.to validate_length_of(:version).is_at_most(255) }
  end

  describe 'uniqueness' do
    it 'rejects a duplicate identifier and version in the same project' do
      existing = create(:swift_package_metadatum)
      duplicate = build(:swift_package_metadatum,
        project: existing.project, identifier: existing.identifier, version: existing.version)

      expect(duplicate).to be_invalid
    end
  end

  describe 'identifier' do
    it 'is derived from the package name, lowercased, when not set' do
      package = create(:swift_package, name: 'mona.LinkedList')

      metadatum = described_class.create!(package: package, project: package.project)

      expect(metadatum.identifier).to eq('mona.linkedlist')
    end

    it 'keeps an explicitly provided identifier' do
      metadatum = build(:swift_package_metadatum, identifier: 'given.value')

      metadatum.valid?

      expect(metadatum.identifier).to eq('given.value')
    end
  end

  describe '.for_project_and_identifier' do
    let_it_be(:project) { create(:project) }
    let_it_be(:other_project) { create(:project) }
    let_it_be(:matching) do
      create(:swift_package_metadatum, package: create(:swift_package, project: project, name: 'mona.LinkedList'))
    end

    before_all do
      create(:swift_package_metadatum, package: create(:swift_package, project: project, name: 'mona.HashMap'))
      create(:swift_package_metadatum, package: create(:swift_package, project: other_project, name: 'mona.LinkedList'))
    end

    it 'returns only rows matching the project and identifier' do
      expect(described_class.for_project_and_identifier(project, 'mona.linkedlist')).to contain_exactly(matching)
    end
  end
end
