# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Static Object External Storage Content Security Policy', feature_category: :web_ide do
  let_it_be(:user) { create(:user) }

  shared_context 'with feature disabled' do
    before do
      stub_application_setting(static_objects_external_storage_url: nil)
    end
  end

  it_behaves_like 'setting CSP', 'connect-src' do
    let_it_be(:allowlisted_url) { 'https://static-objects.test' }
    let_it_be(:extended_controller_class) { IdeController }

    subject do
      visit ide_path

      response_headers['Content-Security-Policy']
    end

    before do
      stub_application_setting(
        static_objects_external_storage_url: allowlisted_url,
        static_objects_external_storage_auth_token: 'letmein'
      )

      sign_in(user)
    end
  end
end
