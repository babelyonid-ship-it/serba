# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::GithubImport::Importer::IssueAndLabelLinksImporter, feature_category: :importers do
  describe '#execute' do
    it 'imports an issue and its labels' do
      issue = instance_double(Gitlab::GithubImport::Representation::Issue)
      project = instance_double('Project') # rubocop:disable RSpec/VerifiedDoubleReference -- fast_spec_helper does not load Project
      client = instance_double('Gitlab::GithubImport::Client') # rubocop:disable RSpec/VerifiedDoubleReference -- fast_spec_helper does not load Faraday
      label_links_instance = instance_double(Gitlab::GithubImport::Importer::LabelLinksImporter)
      importer = described_class.new(issue, project, client)

      expect(Gitlab::GithubImport::Importer::IssueImporter)
        .to receive(:import_if_issue)
        .with(issue, project, client)

      expect(Gitlab::GithubImport::Importer::LabelLinksImporter)
        .to receive(:new)
        .with(issue, project, client)
        .and_return(label_links_instance)

      expect(label_links_instance)
        .to receive(:execute)

      importer.execute
    end
  end
end
