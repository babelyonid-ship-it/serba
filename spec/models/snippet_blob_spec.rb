# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SnippetBlob, feature_category: :source_code_management do
  let(:snippet) { build_stubbed(:project_snippet) }

  subject(:snippet_blob) { described_class.new(snippet) }

  describe '#id' do
    it 'returns the snippet ID' do
      expect(snippet_blob.id).to eq(snippet.id)
    end
  end

  describe '#name' do
    it 'returns the snippet file name' do
      expect(snippet_blob.name).to eq(snippet.file_name)
    end
  end

  describe '#size' do
    it 'returns the data size' do
      expect(snippet_blob.size).to eq(snippet_blob.data.bytesize)
    end
  end

  describe '#data' do
    it 'returns the snippet content' do
      expect(snippet_blob.data).to eq(snippet.content)
    end
  end
end
