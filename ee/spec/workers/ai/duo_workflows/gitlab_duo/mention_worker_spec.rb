# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::GitlabDuo::MentionWorker, feature_category: :duo_chat do
  let_it_be(:project) { create(:project) }
  let_it_be(:issue) { create(:issue, project: project) }
  let_it_be(:note) { create(:note, noteable: issue, project: project) }

  let(:mention_service) { instance_double(::Ai::DuoWorkflows::GitlabDuo::MentionService, execute: nil) }

  before do
    allow(::Ai::DuoWorkflows::GitlabDuo::MentionService).to receive(:new).and_return(mention_service)
  end

  it 'answers the mention with the GitLab Duo flow', :aggregate_failures do
    described_class.new.perform(note.id)

    expect(::Ai::DuoWorkflows::GitlabDuo::MentionService).to have_received(:new).with(note)
    expect(mention_service).to have_received(:execute)
  end

  it 'does nothing when the note no longer exists' do
    described_class.new.perform(non_existing_record_id)

    expect(::Ai::DuoWorkflows::GitlabDuo::MentionService).not_to have_received(:new)
  end

  it 'is not retried, so a failure after the session starts cannot start a second one' do
    expect(described_class.get_sidekiq_options['retry']).to be(false)
  end
end
