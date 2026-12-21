# frozen_string_literal: true

require 'spec_helper'

RSpec.describe StubRequests, feature_category: :tooling do
  include described_class

  describe '#stub_full_request' do
    it 'stubs the request Gitlab::HTTP sends to the stubbed IP address' do
      request_stub = stub_full_request('https://example.com/path')

      Gitlab::HTTP.get('https://example.com/path')

      expect(request_stub).to have_been_requested
    end
  end
end
