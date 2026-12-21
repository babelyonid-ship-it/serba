# frozen_string_literal: true

require 'rubocop_spec_helper'
require_relative '../../rubocop/docs_anchor_helpers'
require_relative '../../rubocop/cop/gitlab/documentation_links/link'
require_relative '../../rubocop/cop/gitlab/documentation_links/hardcoded_url'

RSpec.describe RuboCop::DocsAnchorHelpers, feature_category: :tooling do
  let(:page) { 'doc/api/custom_attributes.md' }

  let(:cop) do
    Class.new do
      include RuboCop::DocsAnchorHelpers

      public :anchor_exists_in_markdown?
    end.new
  end

  before do
    cop.class.anchors_by_docs_file = {}

    allow(File).to receive(:read).and_call_original
    allow(File).to receive(:read).with(page).and_return(<<~MARKDOWN)
      # Custom attributes

      ## Set a custom attribute
    MARKDOWN
  end

  describe '#anchor_exists_in_markdown?' do
    it 'returns true when there is no anchor to check' do
      expect(cop.anchor_exists_in_markdown?(nil, page)).to be(true)
    end

    it 'returns true when the anchor is a heading in the page' do
      expect(cop.anchor_exists_in_markdown?('set-a-custom-attribute', page)).to be(true)
    end

    it 'returns false when the anchor is not a heading in the page' do
      expect(cop.anchor_exists_in_markdown?('no-such-heading', page)).to be(false)
    end
  end

  # Doc edits must not invalidate the RuboCop cache. The `rubocop-docs` CI job runs the cops uncached instead.
  describe 'RuboCop cache key' do
    [
      RuboCop::Cop::Gitlab::DocumentationLinks::Link,
      RuboCop::Cop::Gitlab::DocumentationLinks::HardcodedUrl
    ].each do |cop_class|
      it "does not depend on docs for #{cop_class}" do
        expect(cop_class.new.external_dependency_checksum).to be_nil
      end
    end
  end

  describe 'scripts/rubocop-doc-links.sh' do
    let(:script) { File.read(File.expand_path('../../scripts/rubocop-doc-links.sh', __dir__)) }
    let(:file_pattern) { Regexp.new(script[/^FILE_PATTERN='([^']+)'/, 1]) }
    let(:cops_using_helpers) do
      Dir[File.expand_path('../../rubocop/cop/**/*.rb', __dir__)].each { |file| require file }

      RuboCop::Cop::Base.descendants.select { |cop| cop < described_class }.map(&:cop_name)
    end

    it 'lists every cop that uses the docs helpers' do
      expect(script[/^COPS='([^']+)'/, 1].split(',')).to match_array(cops_using_helpers)
    end

    it 'selects the files the cops inspect' do
      matched = RuboCop::Cop::Gitlab::DocumentationLinks::Link::RESTRICT_ON_SEND.to_a + ['https://docs.gitlab.com/user/']

      expect(matched).to all(match(file_pattern))
    end
  end
end
