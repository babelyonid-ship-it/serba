# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Sidebars::Explore::Menus::TopicsMenu, feature_category: :groups_and_projects do
  let_it_be(:user) { build(:user) }

  let(:current_user) { user }
  let(:context) { Sidebars::Context.new(current_user: current_user, container: nil) }

  subject(:menu) { described_class.new(context) }

  it 'renders the correct link' do
    expect(menu.link).to match "explore/projects/topics"
  end

  it 'renders the correct title' do
    expect(menu.title).to eq "Topics"
  end

  describe '#render?' do
    using RSpec::Parameterized::TableSyntax

    where(:anonymous, :setting_enabled, :rendered) do
      false | false | true
      false | true  | true
      true  | false | true
      true  | true  | false
    end

    with_them do
      let(:current_user) { anonymous ? nil : user }

      before do
        stub_application_setting(project_topics_require_authentication: setting_enabled)
      end

      it { expect(menu.render?).to be(rendered) }
    end
  end
end
