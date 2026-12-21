# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Peek::Views::Gitaly, :request_store, feature_category: :gitaly do
  subject(:view) { described_class.new }

  before do
    allow(Gitlab::PerformanceBar).to receive(:enabled_for_request?).and_return(true)
  end

  describe '#results' do
    let(:call_details) do
      {
        duration: 0.01,
        request: request,
        feature: 'repository_service#find_commit'
      }
    end

    before do
      Gitlab::GitalyClient.add_call_details(call_details)
    end

    context 'when the request has blank and non-blank values' do
      let(:request) do
        { repository: { relative_path: 'a.git' }, revision: 'master', empty: '', missing: nil, list: [] }
      end

      it 'omits blank values from the pretty-printed request' do
        detail = view.results[:details].first

        expect(detail[:request]).to eq({ repository: { relative_path: 'a.git' }, revision: 'master' }.pretty_inspect)
      end

      it 'reports the duration in milliseconds' do
        expect(view.results[:details].first[:duration]).to eq(10.0)
      end
    end

    context 'when the request is nil' do
      let(:request) { nil }

      it 'returns an empty pretty-printed request' do
        expect(view.results[:details].first[:request]).to eq({}.pretty_inspect)
      end
    end
  end
end
