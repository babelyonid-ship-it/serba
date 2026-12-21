# frozen_string_literal: true

RSpec.shared_context 'with an instance licensed to configure AI models' do
  before do
    stub_licensed_features(self_hosted_models: true)
    create(:gitlab_subscription_add_on_purchase, :duo_enterprise, :active, :self_managed)
  end
end
