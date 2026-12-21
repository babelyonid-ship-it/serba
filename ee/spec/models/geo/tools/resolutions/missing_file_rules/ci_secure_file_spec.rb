# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Geo::Tools::Resolutions::MissingFileRules::CiSecureFile, feature_category: :geo_replication do
  subject(:rule) { described_class.new(types: %w[ci_secure_file]) }

  let_it_be(:group) { create(:group, name: 'test_group') }
  let_it_be(:project) { create(:project, namespace: group, path: 'test_project') }
  let(:secure_file) { build_stubbed(:ci_secure_file, project: project, name: 'cert.p12') }

  describe '#keep?' do
    it 'does not keep the record by default' do
      expect(rule.keep?(secure_file)).to be(false)
    end

    it 'keeps a record with an empty project' do
      allow(secure_file).to receive(:project).and_return(nil)
      expect(rule.keep?(secure_file)).to be(true)
    end
  end

  describe '#describe' do
    it 'includes the id, name and project path' do
      expect(rule.describe(secure_file))
        .to eq("Ci::SecureFile ##{secure_file.id} (cert.p12) in test_group/test_project")
    end

    it 'says the record is kept when the project is gone' do
      allow(secure_file).to receive(:project).and_return(nil)

      expect(rule.describe(secure_file))
        .to eq("Ci::SecureFile ##{secure_file.id} (cert.p12) kept: has no associated project.")
    end
  end

  describe '#dump_line' do
    it 'includes the model, the project path and the attributes, with the key_data', :aggregate_failures do
      line = rule.dump_line(secure_file)

      expect(line[:model]).to eq('Ci::SecureFile')
      expect(line[:project_path]).to eq('test_group/test_project')
      expect(line[:attributes])
        .to include('id' => secure_file.id, 'name' => 'cert.p12', 'key_data' => secure_file.key_data)
    end

    it 'has a nil project path when the project is gone' do
      allow(secure_file).to receive(:project).and_return(nil)

      expect(rule.dump_line(secure_file)[:project_path]).to be_nil
    end
  end
end
