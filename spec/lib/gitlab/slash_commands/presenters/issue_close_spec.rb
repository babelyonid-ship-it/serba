# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::SlashCommands::Presenters::IssueClose, feature_category: :team_planning do
  let(:project) { create(:project) }
  let(:issue) { create(:issue, project: project) }
  let(:attachment) { subject[:attachments].first }

  subject(:response) { described_class.new(issue).present }

  it { is_expected.to be_a(Hash) }

  it 'shows the issue' do
    expect(response[:response_type]).to be(:in_channel)
    expect(response).to have_key(:attachments)
    expect(attachment[:title]).to start_with(issue.title)
  end

  context 'with confidential issue' do
    let(:issue) { create(:issue, :confidential, project: project) }

    it 'shows an ephemeral response' do
      expect(response[:response_type]).to be(:ephemeral)
    end
  end
end
