# frozen_string_literal: true

# Needs `rate_limited_request`. `rate_limited_side_effect` is an optional block whose value the
# request would change if it got past the limit.
RSpec.shared_examples 'a per-user Duo session rate limit' do |key|
  let(:limit_args) { [anything, anything, key, { scope: { user: have_attributes(id: user.id) } }] }
  let(:rate_limited_side_effect) { nil }

  it 'counts the request against the user' do
    expect(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?).with(*limit_args).and_return(false)

    rate_limited_request
  end

  context 'when the limit is reached' do
    before do
      allow(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?).with(*limit_args).and_return(true)
    end

    it 'returns 429 without doing the work', :aggregate_failures do
      if rate_limited_side_effect
        expect { rate_limited_request }.not_to change { rate_limited_side_effect.call }
      else
        rate_limited_request
      end

      expect(response).to have_gitlab_http_status(:too_many_requests)
      expect(response.headers['RateLimit-Name']).to eq(key.to_s)
    end
  end
end
