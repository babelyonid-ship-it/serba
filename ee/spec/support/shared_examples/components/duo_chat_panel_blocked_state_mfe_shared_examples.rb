# frozen_string_literal: true

RSpec.shared_examples 'a Duo Chat panel blocked state rendered from the MFE' do
  describe 'MFE source' do
    it 'loads the bundled MFE' do
      is_expected.to have_css('#duo-chat-panel[data-mfe-local-mode="true"]')
      is_expected.to have_no_css('#duo-chat-panel[data-mfe-server-origin]')
    end

    context 'when in development with MFE_SERVER_ORIGIN set' do
      let(:mfe_server_origin) { 'http://localhost:4001' }

      before do
        stub_rails_env('development')
        stub_env('MFE_SERVER_ORIGIN', mfe_server_origin)
      end

      it 'loads the MFE from the server origin' do
        is_expected.to have_css('#duo-chat-panel[data-mfe-local-mode="false"]')
        is_expected.to have_css("#duo-chat-panel[data-mfe-server-origin='#{mfe_server_origin}']")
      end
    end
  end
end
