# frozen_string_literal: true

module QA
  RSpec.describe Page::Main::Menu do
    describe '#go_to_admin_area' do
      subject(:menu) { described_class.new }

      let(:new_session) { instance_double(Page::Admin::NewSession, set_password: nil, click_enter_admin_mode: nil) }

      before do
        allow(menu).to receive_messages(click_element: nil, expand_sidebar_if_collapsed: nil)
        allow(menu).to receive(:has_text?).with('Enter admin mode', wait: 10).and_return(asks_for_password)
        allow(Page::Admin::NewSession).to receive(:perform).and_yield(new_session)
        allow(Runtime::User::Store).to receive(:admin_password).and_return('admin-password')
      end

      context 'when admin mode asks for the password' do
        let(:asks_for_password) { true }

        it 'enters the admin password' do
          menu.go_to_admin_area

          expect(new_session).to have_received(:set_password).with('admin-password').ordered
          expect(new_session).to have_received(:click_enter_admin_mode).ordered
        end
      end

      context 'when admin mode does not ask for the password' do
        let(:asks_for_password) { false }

        it 'does not enter the admin password' do
          menu.go_to_admin_area

          expect(Page::Admin::NewSession).not_to have_received(:perform)
        end
      end
    end
  end
end
