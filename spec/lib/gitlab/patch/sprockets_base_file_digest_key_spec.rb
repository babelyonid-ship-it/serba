# frozen_string_literal: true

require 'fast_spec_helper'
require 'sprockets'

RSpec.describe Gitlab::Patch::SprocketsBaseFileDigestKey, feature_category: :tooling do
  let(:environment) do
    Sprockets::Environment.new.tap { |env| env.singleton_class.prepend(described_class) }
  end

  describe '#file_digest' do
    context 'when the file exists' do
      let(:path) { File.expand_path(__FILE__) }

      it 'returns the digest of the file' do
        expect(environment.file_digest(path)).to eq(environment.stat_digest(path, environment.stat(path)))
      end

      it 'keys the cache on the file contents instead of the mtime' do
        digest = environment.stat_digest(path, environment.stat(path))

        expect(environment.cache).to receive(:fetch)
          .with(a_string_ending_with(environment.integrity_uri(digest)))
          .and_call_original

        environment.file_digest(path)
      end
    end

    context 'when the file does not exist' do
      it 'returns nil' do
        expect(environment.file_digest(File.expand_path('does_not_exist.js', __dir__))).to be_nil
      end
    end
  end
end
