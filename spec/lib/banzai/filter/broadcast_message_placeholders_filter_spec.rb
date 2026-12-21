# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Banzai::Filter::BroadcastMessagePlaceholdersFilter, feature_category: :markdown do
  include FilterSpecHelper

  subject(:result) { filter(text, current_user: user, broadcast_message_placeholders: true).to_html }

  describe 'when current user is set' do
    let_it_be(:user) { create(:user, email: "helloworld@example.com", name: "GitLab Tanunki :)") }

    context 'with a placeholder in text' do
      let(:text) { 'Email: {{email}}' }

      it { expect(result).to eq("Email: #{user.email}") }
    end

    context 'with a placeholder in a link' do
      let(:text) { '<a href="http://example.com?email={{email}}">link</a>' }

      it { expect(result).to eq("<a href=\"http://example.com?email=helloworld%40example.com\">link</a>") }
    end

    context 'with a placeholder in an escaped link' do
      let(:text) { '<a href="http://example.com?name=%7B%7Bname%7D%7D">link</a>' }

      it { expect(result).to eq("<a href=\"http://example.com?name=GitLab+Tanunki+%3A%29\">link</a>") }
    end

    context 'with empty text' do
      let(:text) { " " }

      it { expect(result).to eq(" ") }
    end

    context 'with multiple placeholders in a given text' do
      let(:text) { "{{email}} {{name}}" }

      it { expect(result).to eq("#{user.email} #{user.name}") }
    end

    context 'for available placeholders' do
      context 'for the email of the user' do
        let(:text) { "{{email}}" }

        it { expect(result).to eq(user.email) }
      end

      context 'for the name of the user' do
        let(:text) { "{{name}}" }

        it { expect(result).to eq(user.name) }
      end

      context 'for the ID of the user' do
        let(:text) { "{{user_id}}" }

        it { expect(result).to eq(user.id.to_s) }
      end

      context 'for the username of the user' do
        let(:text) { "{{username}}" }

        it { expect(result).to eq(user.username) }
      end

      context 'for the instance_id' do
        before do
          stub_application_setting(uuid: '123')
        end

        let(:text) { "{{instance_id}}" }

        it { expect(result).to eq(Gitlab::CurrentSettings.uuid) }
      end
    end
  end

  describe 'when there is no current user set' do
    let(:user) { nil }

    context 'when the placeholder is replaced with an empty string' do
      let(:text) { "Email: {{email}}" }

      it { expect(result).to eq("Email: ") }
    end
  end

  it_behaves_like 'pipeline timing check'
end
